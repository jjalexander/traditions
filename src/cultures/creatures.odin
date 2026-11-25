package cultures

import "core:math"
import "core:strconv"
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
	// MasterType's numbers OR'd together: human 2, male 4, female 8, child 16,
	// baby 32 (person_colors.odin).
	master_type:    int,
	// The type's RemapRandom lines in Creature_Set.remap_random.
	remap_random:   Remap_Random_List,
	// `JobWalkRange` (type+0x168, getter 0x411ff4) and `WalkRange`: how far the
	// trade searches for work, and for food and tools (0x453ddf).
	job_walk_range: int,
	walk_range:     int,
	// `WalkOn` values ORed together (CT+0x164, list parser 0x402adb). Bit 256
	// marks a directly controlled type: beer instead of eating, naps outdoors
	// (0x455147; needs.odin).
	walk_on:        int,
	// `Equipment` values ORed together (CT+0x18c): 1 wooden tool, 2 iron tool,
	// 4 shoes; what the equipment step lets him fetch (0x45acd1; shoes always).
	equipment:      int,
	// `AttackDefense A D` (type+0x1c2/+0x1c3) and `AttackRange R G`
	// (+0x1c4/+0x1c5): attack, defence in percent, attack radius and guard radius
	// in hex cells. Only the 14 soldier types declare them (combat_config.odin).
	attack:             int,
	defence:            int,
	has_attack_defense: bool,
	attack_range:       int,
	guard_range:        int,
	has_attack_range:   bool,
	// The type's `Animation`, `AnimationX` and `WalkType` slots in
	// Creature_Set.slots: what it plays or walks with for each action (slot 1000
	// the walk out, 2000 the work and the walk home with the product, 1002 pick
	// up, 1003 put down, 2001/2007/2008 a workshop's work; production.odin).
	first_slot:     int,
	slot_count:     int,
	// An animal's `Corpse` landscape element ("" for none) and `AnimalHuntable`
	// (economy_animals.odin).
	corpse:         string,
	huntable:       bool,
}

Creature_Slot :: struct {
	slot:  int,
	walk:  bool,
	// One animation, or six by direction (E, SE, SW, W, NW, NE) for AnimationX;
	// the walk style's name for a WalkType.
	names: [6]string,
	count: int,
}

Creature_Set :: struct {
	definition:        Definition,
	types:             [dynamic]Creature_Type,
	remap_random:      Remap_Random_Store,
	slots:             [dynamic]Creature_Slot,
	unmodelled_fields: int,
}

// creature_slot finds a creature type's animation (walk false) or walk style
// (walk true) for a slot.
creature_slot :: proc(set: ^Creature_Set, creature: ^Creature_Type, slot: int, walk: bool) -> (^Creature_Slot, bool) {
	for i in creature.first_slot ..< creature.first_slot + creature.slot_count {
		entry := &set.slots[i]
		if entry.slot == slot && entry.walk == walk { return entry, true }
	}
	return nil, false
}

destroy_creature_set :: proc(set: ^Creature_Set) {
	if set == nil { return }
	delete(set.types)
	delete(set.slots)
	destroy_remap_random_store(&set.remap_random)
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
	set.remap_random.lines = make([dynamic]Remap_Random_Line, allocator)
	set.remap_random.options = make([dynamic]Remap_Random_Option, allocator)
	set.slots = make([dynamic]Creature_Slot, allocator)
	success := false
	defer if !success {
		delete(set.types)
		delete(set.slots)
		destroy_remap_random_store(&set.remap_random)
		destroy_definition(&set.definition)
	}
	for &section in set.definition.sections {
		if section.kind != "CreatureType" { continue }
		creature := Creature_Type{remap_random = {first_line = len(set.remap_random.lines)}, first_slot = len(set.slots)}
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
				if slot, slot_ok := definition_integer(field.args[1]); slot_ok {
					entry := Creature_Slot{slot = slot, walk = true, count = 1}
					entry.names[0] = field.args[0]
					append(&set.slots, entry)
					creature.slot_count += 1
				}
			case "Animation", "AnimationX":
				// Animation "<name>" <slot> <flag>; AnimationX "<E>" ... "<NE>" <slot> <flag>.
				names := field.key == "Animation" ? 1 : 6
				slot, slot_ok := definition_integer(len(field.args) == names + 2 ? field.args[names] : "")
				if !slot_ok { set.unmodelled_fields += 1; continue }
				entry := Creature_Slot{slot = slot, count = names}
				for i in 0 ..< names { entry.names[i] = field.args[i] }
				append(&set.slots, entry)
				creature.slot_count += 1
			case "JobWalkRange", "WalkRange":
				value, value_ok := definition_integer(len(field.args) == 1 ? field.args[0] : "")
				if !value_ok || value < 0 { return Creature_Set{}, .Invalid_Field }
				if field.key == "JobWalkRange" { creature.job_walk_range = value } else { creature.walk_range = value }
			case "WalkOn":
				// A list of values, ORed (0x402adb); an unreadable one is counted, not fatal.
				for arg in field.args {
					value, value_ok := definition_integer(arg)
					if !value_ok || value < 0 { set.unmodelled_fields += 1; continue }
					creature.walk_on |= value
				}
			case "Equipment":
				for arg in field.args {
					value, value_ok := definition_integer(arg)
					if !value_ok || value < 0 { set.unmodelled_fields += 1; continue }
					creature.equipment |= value
				}
			case "AttackDefense", "AttackRange":
				first, first_ok := definition_integer(len(field.args) == 2 ? field.args[0] : "")
				second, second_ok := definition_integer(len(field.args) == 2 ? field.args[1] : "")
				if !first_ok || !second_ok || first < 0 || second < 0 || first > 255 || second > 255 { return Creature_Set{}, .Invalid_Field }
				if field.key == "AttackDefense" {
					creature.attack, creature.defence, creature.has_attack_defense = first, second, true
				} else {
					creature.attack_range, creature.guard_range, creature.has_attack_range = first, second, true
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
			case "MasterType":
				if len(field.args) < 1 { return Creature_Set{}, .Invalid_Field }
				for arg in field.args {
					flag, flag_ok := definition_integer(arg)
					if !flag_ok || flag <= 0 { return Creature_Set{}, .Invalid_Field }
					creature.master_type |= flag
				}
			case "RemapRandom":
				line, line_ok := parse_remap_random_line(&set.remap_random, field.args[:])
				if !line_ok { return Creature_Set{}, .Invalid_Field }
				append(&set.remap_random.lines, line)
				creature.remap_random.line_count += 1
			case "Corpse":
				// Corpse "<landscape>": the cadaver a kill leaves (0x411203(id, 1)).
				if len(field.args) != 1 { return Creature_Set{}, .Invalid_Field }
				creature.corpse = field.args[0]
			case "AnimalHuntable":
				// The only Animal* flag the game reads (accessor 0x402f83 +6;
				// animal_trades.md 2.4): hunters target it, regions count it.
				creature.huntable = true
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
	name:          string,
	horizontal:    [6]string,
	vertical:      [2]string,
	// Declared by the walk table itself; the mission reads WalkSpeed to move a creature, and
	// combat's turns follow TurnSpeed (turn_ticks_for, combat_config.odin).
	walk_speed:     int,
	has_walk_speed: bool,
	turn_speed:     int,
	// `WaitAnimation <name>` lines, in file order: the idle wait picks one by
	// sim rand % count (0x408968). `WaitAnimationX` (directional waits) and
	// `TurnFrames` are not read: no researched mechanic uses them yet.
	wait_animations:     [WALK_MAX_WAIT_ANIMATIONS]string,
	wait_animation_count: int,
}

WALK_MAX_WAIT_ANIMATIONS :: 8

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
			case "WalkSpeed":
				if len(field.args) != 1 { return Walk_Set{}, .Invalid_Field }
				speed, speed_ok := strconv.parse_int(field.args[0])
				if !speed_ok || speed < 0 { return Walk_Set{}, .Invalid_Field }
				walk.walk_speed = speed
				walk.has_walk_speed = true
			case "TurnSpeed":
				if len(field.args) != 1 { return Walk_Set{}, .Invalid_Field }
				turn, turn_ok := strconv.parse_int(field.args[0])
				if !turn_ok || turn < 0 { return Walk_Set{}, .Invalid_Field }
				walk.turn_speed = turn
			case "WaitAnimation":
				if len(field.args) != 1 { return Walk_Set{}, .Invalid_Field }
				if walk.wait_animation_count < WALK_MAX_WAIT_ANIMATIONS {
					walk.wait_animations[walk.wait_animation_count] = field.args[0]
					walk.wait_animation_count += 1
				}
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

// WalkAnimation declares six horizontal directions in this order; the two vertical ones are
// north then south. The mapping is authored order, not a guess.
WALK_HORIZONTAL_ORDER :: [6]string{"East", "South-East", "South-West", "West", "North-West", "North-East"}

// walk_direction_animation picks the declared animation for a travel direction in screen
// space (x right, y down). Entries that are empty stay unresolved rather than substituted.
walk_direction_animation :: proc(walk: ^Walk_Type, dx, dy: f32) -> (string, bool) {
	name := ""
	angle := math.atan2(dy, dx) * 180 / math.PI
	switch {
	case angle >= -22.5 && angle < 22.5: name = walk.horizontal[0]
	case angle >= 22.5 && angle < 67.5: name = walk.horizontal[1]
	case angle >= 67.5 && angle < 112.5: name = walk.vertical[1]
	case angle >= 112.5 && angle < 157.5: name = walk.horizontal[2]
	case angle >= 157.5 || angle < -157.5: name = walk.horizontal[3]
	case angle >= -157.5 && angle < -112.5: name = walk.horizontal[4]
	case angle >= -112.5 && angle < -67.5: name = walk.vertical[0]
	case angle >= -67.5 && angle < -22.5: name = walk.horizontal[5]
	}
	return name, name != ""
}

// creature_walk_animation resolves a travel direction through the walk table to a concrete
// animation that has frames.
creature_walk_animation :: proc(animations: ^Animation_Set, walks: ^Walk_Set, walk_type: string, dx, dy: f32) -> (int, bool) {
	if animations == nil || walks == nil { return 0, false }
	walk, walk_found := find_walk_type(walks, walk_type)
	if !walk_found { return 0, false }
	name, name_ok := walk_direction_animation(walk, dx, dy)
	if !name_ok { return 0, false }
	for &animation, i in animations.animations {
		if len(animation.bobs) == 0 { continue }
		if strings.equal_fold(animation.name, name) { return i, true }
	}
	return 0, false
}

// WALK_SPEED_UNITS_PER_PIXEL is our reading of the declared WalkSpeed value: the walk table
// stores it in eighth-pixel units per animation frame, so 24 means three pixels a frame.
// The authored number and the frame clock both come from the installation; only this unit
// conversion is ours, and it lives here so it can be corrected in one place.
WALK_SPEED_UNITS_PER_PIXEL :: 8.0

// walk_speed_pixels_per_second converts the declared walk speed to world pixels per second
// using the installation's animation frame clock (ANIMATION_FRAME_SECONDS).
walk_speed_pixels_per_second :: proc(walk: ^Walk_Type) -> f32 {
	if walk == nil || !walk.has_walk_speed || walk.walk_speed <= 0 { return 0 }
	return f32(walk.walk_speed) / WALK_SPEED_UNITS_PER_PIXEL / f32(ANIMATION_FRAME_SECONDS)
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
