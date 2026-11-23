package cultures

import "core:strconv"

Definition_Error :: enum {
	None,
	Invalid_Cif,
	No_Sections,
	Field_Outside_Section,
	Invalid_Field,
	Invalid_Quote,
	Invalid_Integer,
}

Definition_Field :: struct {
	key:  string,
	args: [dynamic]string,
}

Definition_Section :: struct {
	kind:   string,
	fields: [dynamic]Definition_Field,
}

Definition :: struct {
	cif:      Cif,
	sections: [dynamic]Definition_Section,
}

destroy_definition :: proc(definition: ^Definition) {
	for section in definition.sections {
		for field in section.fields {
			for arg in field.args {
				delete(arg)
			}
			delete(field.args)
		}
		delete(section.fields)
	}
	delete(definition.sections)
	destroy_cif(&definition.cif)
	definition^ = Definition{}
}

is_argument_space :: proc(c: u8) -> bool {
	return c == ' ' || c == '\t' || c == '\r' || c == '\n'
}

// Parses the POSIX-style quoting used by the original CIF declarations. Returned
// argument strings are owned by the caller; keys and section kinds borrow CIF text.
parse_field_arguments :: proc(body: string, allocator := context.allocator) -> ([dynamic]string, Definition_Error) {
	args := make([dynamic]string, allocator)
	success := false
	defer if !success {
		for arg in args {
			delete(arg)
		}
		delete(args)
	}
	token := make([dynamic]u8, context.temp_allocator)
	defer delete(token)
	quote: u8
	escaped := false
	token_started := false
	for at := 0; at < len(body); at += 1 {
		c := body[at]
		if escaped {
			append(&token, c)
			escaped = false
			token_started = true
			continue
		}
		if quote != 0 {
			if c == quote {
				quote = 0
				token_started = true
				continue
			}
			if c == '\\' && quote == '"' && at + 1 < len(body) && (body[at + 1] == '\\' || body[at + 1] == '"') {
				escaped = true
				continue
			}
			append(&token, c)
			token_started = true
			continue
		}
		if c == '\\' {
			if at + 1 >= len(body) {
				return nil, .Invalid_Quote
			}
			escaped = true
			token_started = true
			continue
		}
		if c == '"' || c == '\'' {
			quote = c
			token_started = true
			continue
		}
		if is_argument_space(c) {
			if token_started {
				append(&args, string(clone_bytes(token[:], allocator)))
				clear(&token)
				token_started = false
			}
			continue
		}
		append(&token, c)
		token_started = true
	}
	if escaped || quote != 0 {
		return nil, .Invalid_Quote
	}
	if token_started {
		append(&args, string(clone_bytes(token[:], allocator)))
	}
	success = true
	return args, .None
}

clone_bytes :: proc(data: []u8, allocator := context.allocator) -> []u8 {
	result := make([]u8, len(data), allocator)
	copy(result, data)
	return result
}

parse_definition :: proc(data: []u8, allocator := context.allocator) -> (Definition, Definition_Error) {
	definition: Definition
	success := false
	defer if !success {
		destroy_definition(&definition)
	}
	cif, cif_error := parse_cif(data, allocator)
	if cif_error != .None {
		return Definition{}, .Invalid_Cif
	}
	definition.cif = cif
	definition.sections = make([dynamic]Definition_Section, allocator)
	for line in definition.cif.lines {
		if line.kind == 1 {
			append(&definition.sections, Definition_Section{
				kind = line.text,
				fields = make([dynamic]Definition_Field, allocator),
			})
			continue
		}
		if len(definition.sections) == 0 {
			return Definition{}, .Field_Outside_Section
		}
		separator := -1
		for c, i in line.text {
			if c == ' ' || c == '\t' {
				separator = i
				break
			}
		}
		key := line.text
		body := ""
		if separator >= 0 {
			key = line.text[:separator]
			body = line.text[separator + 1:]
		}
		if key == "" {
			return Definition{}, .Invalid_Field
		}
		args, argument_error := parse_field_arguments(body, allocator)
		if argument_error != .None {
			return Definition{}, argument_error
		}
		section_index := len(definition.sections) - 1
		append(&definition.sections[section_index].fields, Definition_Field{key = key, args = args})
	}
	if len(definition.sections) == 0 {
		return Definition{}, .No_Sections
	}
	success = true
	return definition, .None
}

definition_integer :: proc(text: string) -> (int, bool) {
	value, ok := strconv.parse_i64_of_base(text, 10)
	if !ok || value < i64(min(int)) || value > i64(max(int)) {
		return 0, false
	}
	return int(value), true
}

section_name :: proc(section: ^Definition_Section) -> (string, bool) {
	found := ""
	count := 0
	for field in section.fields {
		if entry_name_equal(field.key, "Name") {
			count += 1
			if len(field.args) == 1 {
				found = field.args[0]
			}
		}
	}
	return found, count == 1 && found != ""
}

definition_has_kind :: proc(definition: ^Definition, kind: string) -> int {
	count := 0
	for section in definition.sections {
		if section.kind == kind {
			count += 1
		}
	}
	return count
}
