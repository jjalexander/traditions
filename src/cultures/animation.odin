package cultures

// The original animation clock advances one frame per 71 ms for animated
// sequences. Landscape placements use the same timer, so they are not given an
// independent cadence.
ANIMATION_FRAME_SECONDS :: 0.071
// AnimationType `Mode`: 0 loops, anything else plays once and holds the last
// frame; 1 is the default when the line is absent (0x4019c5, 0x414b97).
ANIMATION_MODE_LOOP :: 0
ANIMATION_MODE_ONCE :: 1

Animation_Error :: enum {
	None,
	Invalid_Definition,
	Unknown_Section,
	Unknown_Field,
	Missing_Field,
	Invalid_Field,
	Invalid_Value,
}

Animation_Event :: struct {
	frame, value: int,
}

Animation :: struct {
	name:                    string,
	bob_library:             string,
	bob_offset:              int,
	frames:                  int,
	bobs:                    [dynamic]int,
	speed:                   int,
	shadow_bob_library:      string,
	shadow_bob_offset:       int,
	mode:                    int,
	carry_good_remap_tables: [dynamic]string,
	has_start_direction:     bool,
	start_direction:         int,
	has_end_direction:       bool,
	end_direction:           int,
	events:                  [dynamic]Animation_Event,
	event_sounds:            [dynamic]string,
	replays:                 [dynamic]int,
}

Animation_Set :: struct {
	definition: Definition,
	animations: [dynamic]Animation,
}

animation_singular_field :: proc(key: string) -> bool {
	switch key {
	case "Name", "BobLibrary", "BobOffset", "Frames", "Speed", "ShadowBobLibrary",
	     "ShadowBobOffset", "Mode", "StartDirection", "EndDirection":
		return true
	}
	return false
}

animation_repeated_field :: proc(key: string) -> bool {
	switch key {
	case "Bobs", "CarryGoodRemapTables", "Event", "EventSound", "Replays":
		return true
	}
	return false
}

one_animation_value :: proc(section: ^Definition_Section, key: string) -> (string, bool) {
	found: string
	occurrences := 0
	for field in section.fields {
		if entry_name_equal(field.key, key) {
			occurrences += 1
			if len(field.args) == 1 {
				found = field.args[0]
			} else {
				return "", false
			}
		}
	}
	return found, occurrences == 1
}

animation_integer_value :: proc(section: ^Definition_Section, key: string) -> (int, bool) {
	text, ok := one_animation_value(section, key)
	if !ok {
		return 0, false
	}
	return definition_integer(text)
}

animation_field_ok :: proc(field: ^Definition_Field) -> bool {
	return animation_singular_field(field.key) || animation_repeated_field(field.key)
}

build_animation :: proc(section: ^Definition_Section, allocator := context.allocator) -> (Animation, Animation_Error) {
	animation: Animation
	animation.bobs = make([dynamic]int, allocator)
	animation.carry_good_remap_tables = make([dynamic]string, allocator)
	animation.events = make([dynamic]Animation_Event, allocator)
	animation.event_sounds = make([dynamic]string, allocator)
	animation.replays = make([dynamic]int, allocator)
	success := false
	defer if !success {
		destroy_animation(&animation)
	}
	ok: bool
	animation.name, ok = one_animation_value(section, "NAME")
	if !ok {
		return Animation{}, .Missing_Field
	}
	animation.bob_library, ok = one_animation_value(section, "BOBLIBRARY")
	if !ok {
		return Animation{}, .Missing_Field
	}
	animation.shadow_bob_library, ok = one_animation_value(section, "SHADOWBOBLIBRARY")
	if !ok {
		return Animation{}, .Missing_Field
	}
	animation.bob_offset, ok = animation_integer_value(section, "BOBOFFSET")
	if !ok {
		return Animation{}, .Invalid_Value
	}
	animation.frames, ok = animation_integer_value(section, "FRAMES")
	if !ok {
		return Animation{}, .Invalid_Value
	}
	animation.speed, ok = animation_integer_value(section, "SPEED")
	if !ok {
		return Animation{}, .Invalid_Value
	}
	animation.shadow_bob_offset, ok = animation_integer_value(section, "SHADOWBOBOFFSET")
	if !ok {
		return Animation{}, .Invalid_Value
	}
	// Without a Mode line an animation plays once and holds its last frame: the
	// original's parser sets 1 before reading the section (0x4019c5); only a
	// written `Mode 0` loops (stepper 0x414b97).
	mode_text, has_mode := one_animation_value(section, "MODE")
	animation.mode = ANIMATION_MODE_ONCE
	if has_mode {
		animation.mode, ok = definition_integer(mode_text)
		if !ok {
			return Animation{}, .Invalid_Value
		}
	}
	start_text, has_start_direction := one_animation_value(section, "STARTDIRECTION")
	animation.has_start_direction = has_start_direction
	if animation.has_start_direction {
		animation.start_direction, ok = definition_integer(start_text)
		if !ok {
			return Animation{}, .Invalid_Value
		}
	}
	end_text, has_end_direction := one_animation_value(section, "ENDDIRECTION")
	animation.has_end_direction = has_end_direction
	if animation.has_end_direction {
		animation.end_direction, ok = definition_integer(end_text)
		if !ok {
			return Animation{}, .Invalid_Value
		}
	}
	if animation.frames <= 0 || animation.speed <= 0 || animation.bob_offset < 0 || animation.shadow_bob_offset < 0 {
		return Animation{}, .Invalid_Value
	}

	for field in section.fields {
		if entry_name_equal(field.key, "Bobs") {
			for arg in field.args {
				value, valid := definition_integer(arg)
				if !valid || value < 0 {
					return Animation{}, .Invalid_Value
				}
				append(&animation.bobs, value)
			}
		} else if entry_name_equal(field.key, "CarryGoodRemapTables") {
			append(&animation.carry_good_remap_tables, ..field.args[:])
		} else if entry_name_equal(field.key, "Event") {
			if len(field.args) != 2 {
				return Animation{}, .Invalid_Field
			}
			first, first_ok := definition_integer(field.args[0])
			second, second_ok := definition_integer(field.args[1])
			if !first_ok || !second_ok {
				return Animation{}, .Invalid_Value
			}
			append(&animation.events, Animation_Event{frame = first, value = second})
		} else if entry_name_equal(field.key, "EventSound") {
			if len(field.args) != 1 {
				return Animation{}, .Invalid_Field
			}
			append(&animation.event_sounds, field.args[0])
		} else if entry_name_equal(field.key, "Replays") {
			if len(field.args) != 1 {
				return Animation{}, .Invalid_Field
			}
			value, valid := definition_integer(field.args[0])
			if !valid {
				return Animation{}, .Invalid_Value
			}
			append(&animation.replays, value)
		}
	}
	if len(animation.bobs) != animation.frames {
		return Animation{}, .Invalid_Value
	}
	success = true
	return animation, .None
}

destroy_animation :: proc(animation: ^Animation) {
	delete(animation.bobs)
	delete(animation.carry_good_remap_tables)
	delete(animation.events)
	delete(animation.event_sounds)
	delete(animation.replays)
	animation^ = Animation{}
}

parse_animations :: proc(data: []u8, allocator := context.allocator) -> (Animation_Set, Animation_Error) {
	set: Animation_Set
	success := false
	defer if !success {
		destroy_animations(&set)
	}
	definition, definition_error := parse_definition(data, allocator)
	if definition_error != .None {
		return Animation_Set{}, .Invalid_Definition
	}
	set.definition = definition
	set.animations = make([dynamic]Animation, allocator)
	for &section in set.definition.sections {
		if section.kind != "AnimationType" && section.kind != "view_only" {
			return Animation_Set{}, .Unknown_Section
		}
		if section.kind == "view_only" {
			if len(section.fields) != 0 {
				return Animation_Set{}, .Unknown_Field
			}
			continue
		}
			for &field in section.fields {
			if len(field.args) == 0 {
				return Animation_Set{}, .Invalid_Field
			}
			// CIF keys are ASCII case-insensitive in this source's normalized reader;
			// compare their original spelling through the canonical test below.
			if !animation_field_ok(&field) {
				return Animation_Set{}, .Unknown_Field
			}
		}
		animation, error := build_animation(&section, allocator)
		if error != .None {
			return Animation_Set{}, error
		}
		append(&set.animations, animation)
	}
	success = true
	return set, .None
}

destroy_animations :: proc(set: ^Animation_Set) {
	for &animation in set.animations {
		destroy_animation(&animation)
	}
	delete(set.animations)
	destroy_definition(&set.definition)
	set^ = Animation_Set{}
}

Animation_Reference_Error :: enum {
	None,
	Packed_Out_Of_Bounds,
	Shadow_Out_Of_Bounds,
}

Animation_Reference :: struct {
	error: Animation_Reference_Error,
	frame: int,
}

selected_animation_frames :: proc(bobs: []int, offset: int, allocator := context.allocator) -> [dynamic]int {
	frames := make([dynamic]int, 0, len(bobs), allocator)
	for bob in bobs { append(&frames, bob + offset) }
	return frames
}

// animation_bobs_in_library reports whether every bob an animation declares lies
// inside the library's records, first_bob ..< first_bob + records (0x484760).
animation_bobs_in_library :: proc(animation: ^Animation, library: ^Bmd_File) -> bool {
	if library == nil || len(library.sprites) == 0 { return false }
	for bob in animation.bobs {
		if !bmd_bob_in_range(library, animation.bob_offset + bob) { return false }
	}
	return true
}

validate_animation :: proc(animation: ^Animation, packed: ^Bmd_File, shadow: ^Bmd_File) -> Animation_Reference {
	for bob, frame in animation.bobs {
		// Library records start at the header's first bob (0x484760).
		packed_index := animation.bob_offset + bob - int(packed.first_bob)
		if packed_index < 0 || packed_index >= len(packed.sprites) {
			return Animation_Reference{error = .Packed_Out_Of_Bounds, frame = frame}
		}
		if animation.shadow_bob_library != "" && shadow != nil {
			// The original's shadow frame is BobOffset + Bob + ShadowBobOffset (0x414ce1).
			shadow_index := animation.bob_offset + bob + animation.shadow_bob_offset - int(shadow.first_bob)
			if shadow_index < 0 || shadow_index >= len(shadow.sprites) {
				return Animation_Reference{error = .Shadow_Out_Of_Bounds, frame = frame}
			}
		}
	}
	return Animation_Reference{frame = -1}
}
