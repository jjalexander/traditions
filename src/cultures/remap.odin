package cultures

REMAP_CDF_NAME_BYTES :: 30
REMAP_CDF_RECORD_BYTES :: 1318 // name[30], two u32 metadata/count words, 256 remap bytes and 256 source-palette words

Remap_Cdf_Error :: enum {
	None,
	Too_Short,
	Truncated,
	Trailing_Data,
	Invalid_Name,
	Invalid_Count,
	Invalid_Base_Index,
	Invalid_Definition,
	Unknown_Section,
	Unknown_Field,
	Invalid_Field,
	Definition_Mismatch,
}

Cdf_Remap_Table :: struct {
	name:                   string,
	declared_remap_entries: u32,
	declared_palette_entries: u32,
	remap:                  [256]u8,
	palette:                [256]u32, // Source-authoring B, G, R, reserved bytes retained as little-endian words.
}

Cdf_Remap16 :: struct {
	name:       string,
	base_index: u16,
	selector:   u16,
}

Cdf_Remaps :: struct {
	tables:   [dynamic]Cdf_Remap_Table,
	derived:  [dynamic]Cdf_Remap16,
}

Remap_Table_Declaration :: struct {
	name:      string,
	file_name: string,
}

Remap16_Declaration :: struct {
	name:     string,
	base:     string,
	selector: int,
}

Remap_Definitions :: struct {
	definition: Definition,
	tables:     [dynamic]Remap_Table_Declaration,
	derived:    [dynamic]Remap16_Declaration,
}

fixed_cdf_name :: proc(data: []u8, at: int) -> (string, bool) {
	if at < 0 || len(data) - at < REMAP_CDF_NAME_BYTES {
		return "", false
	}
	end := -1
	for i in 0 ..< REMAP_CDF_NAME_BYTES {
		if data[at + i] == 0 {
			end = i
			break
		}
	}
	if end <= 0 {
		return "", false
	}
	for i in end ..< REMAP_CDF_NAME_BYTES {
		if data[at + i] != 0 {
			return "", false
		}
	}
	return string(data[at:at + end]), true
}

parse_cdf_remaps :: proc(data: []u8, allocator := context.allocator) -> (Cdf_Remaps, Remap_Cdf_Error) {
	result: Cdf_Remaps
	success := false
	defer if !success {
		destroy_cdf_remaps(&result)
	}
	if len(data) < 4 {
		return Cdf_Remaps{}, .Too_Short
	}
	count := read_u32(data, 0)
	base_end := u64(4) + u64(count) * REMAP_CDF_RECORD_BYTES
	if base_end > u64(len(data)) {
		return Cdf_Remaps{}, .Truncated
	}
	result.tables = make([dynamic]Cdf_Remap_Table, 0, int(count), allocator)
	at := 4
	for _ in 0 ..< count {
		name, ok := fixed_cdf_name(data, at)
		if !ok {
			return Cdf_Remaps{}, .Invalid_Name
		}
		table: Cdf_Remap_Table
		table.name = name
		table.declared_remap_entries = read_u32(data, at + 30)
		if table.declared_remap_entries > 256 {
			return Cdf_Remaps{}, .Invalid_Count
		}
		copy(table.remap[:], data[at + 34:at + 290])
		table.declared_palette_entries = read_u32(data, at + 290)
		if table.declared_palette_entries > 256 {
			return Cdf_Remaps{}, .Invalid_Count
		}
		for i in 0 ..< 256 {
			table.palette[i] = read_u32(data, at + 294 + i * 4)
		}
		append(&result.tables, table)
		at += REMAP_CDF_RECORD_BYTES
	}
	if len(data) - at < 4 {
		return Cdf_Remaps{}, .Truncated
	}
	derived_count := read_u32(data, at)
	at += 4
	derived_end := u64(at) + u64(derived_count) * 34
	if derived_end > u64(len(data)) {
		return Cdf_Remaps{}, .Truncated
	}
	if derived_end != u64(len(data)) {
		return Cdf_Remaps{}, .Trailing_Data
	}
	result.derived = make([dynamic]Cdf_Remap16, 0, int(derived_count), allocator)
	for _ in 0 ..< derived_count {
		name, ok := fixed_cdf_name(data, at)
		if !ok {
			return Cdf_Remaps{}, .Invalid_Name
		}
		derived := Cdf_Remap16{
			name = name,
			base_index = read_u16(data, at + 30),
			selector = read_u16(data, at + 32),
		}
		if int(derived.base_index) >= len(result.tables) {
			return Cdf_Remaps{}, .Invalid_Base_Index
		}
		append(&result.derived, derived)
		at += 34
	}
	success = true
	return result, .None
}

destroy_cdf_remaps :: proc(remaps: ^Cdf_Remaps) {
	delete(remaps.tables)
	delete(remaps.derived)
	remaps^ = Cdf_Remaps{}
}

parse_remap_definitions :: proc(data: []u8, allocator := context.allocator) -> (Remap_Definitions, Remap_Cdf_Error) {
	result: Remap_Definitions
	success := false
	defer if !success {
		destroy_remap_definitions(&result)
	}
	definition, definition_error := parse_definition(data, allocator)
	if definition_error != .None {
		return Remap_Definitions{}, .Invalid_Definition
	}
	result.definition = definition
	result.tables = make([dynamic]Remap_Table_Declaration, allocator)
	result.derived = make([dynamic]Remap16_Declaration, allocator)
	for &section in result.definition.sections {
		if section.kind != "RemapTable" && section.kind != "RemapTable16" {
			return Remap_Definitions{}, .Unknown_Section
		}
		name, ok := section_name(&section)
		if !ok {
			return Remap_Definitions{}, .Invalid_Field
		}
		file_count := 0
		base_count := 0
		file_name := ""
		base := ""
		selector := -1
		for field in section.fields {
			if section.kind == "RemapTable" {
				if field.key != "Name" && field.key != "FileName" {
					return Remap_Definitions{}, .Unknown_Field
				}
				if field.key == "FileName" {
					file_count += 1
					if len(field.args) == 1 {
						file_name = field.args[0]
					}
				}
			} else {
				if field.key != "Name" && field.key != "RemapTable" {
					return Remap_Definitions{}, .Unknown_Field
				}
				if field.key == "RemapTable" {
					base_count += 1
					if len(field.args) == 2 {
						base = field.args[0]
						value, value_ok := definition_integer(field.args[1])
						selector = value
						if !value_ok {
							selector = -1
						}
					}
				}
			}
		}
		if section.kind == "RemapTable" {
			if file_count != 1 || file_name == "" {
				return Remap_Definitions{}, .Invalid_Field
			}
			append(&result.tables, Remap_Table_Declaration{name = name, file_name = file_name})
		} else {
			if base_count != 1 || base == "" || selector < 0 || selector > 65535 {
				return Remap_Definitions{}, .Invalid_Field
			}
			append(&result.derived, Remap16_Declaration{name = name, base = base, selector = selector})
		}
	}
	success = true
	return result, .None
}

destroy_remap_definitions :: proc(definitions: ^Remap_Definitions) {
	delete(definitions.tables)
	delete(definitions.derived)
	destroy_definition(&definitions.definition)
	definitions^ = Remap_Definitions{}
}

validate_remaps :: proc(remaps: ^Cdf_Remaps, definitions: ^Remap_Definitions) -> Remap_Cdf_Error {
	if len(remaps.tables) != len(definitions.tables) || len(remaps.derived) != len(definitions.derived) {
		return .Definition_Mismatch
	}
	for table, i in remaps.tables {
		if table.name != definitions.tables[i].name {
			return .Definition_Mismatch
		}
	}
	for derived, i in remaps.derived {
		declaration := definitions.derived[i]
		base := remaps.tables[derived.base_index]
		if derived.name != declaration.name || base.name != declaration.base || int(derived.selector) != declaration.selector {
			return .Definition_Mismatch
		}
	}
	return .None
}
