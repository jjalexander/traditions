package cultures

Language_Table_Error :: enum {
	None,
	Too_Short,
	Unsupported_Header,
	Invalid_Index,
	Invalid_Text_Block,
	Invalid_String,
}

Language_Table :: struct {
	text:    []u8,
	offsets: []u32,
	entries: [dynamic]string,
}

// Compiled GUI language tables share CIF's block framing and independently
// seeded substitution stream, but their records are plain NUL-terminated
// strings rather than kind-prefixed section/field lines. String bytes are
// retained verbatim because FNT glyph slots use the original byte encoding.
parse_language_table :: proc(data: []u8, allocator := context.allocator) -> (Language_Table, Language_Table_Error) {
	table: Language_Table
	success := false
	defer if !success { destroy_language_table(&table, allocator) }
	if len(data) < 30 { return table, .Too_Short }

	signature := read_u16(data, 0)
	version := read_u16(data, 2)
	count := read_u32(data, 4)
	second_count := read_u32(data, 8)
	tag := read_u32(data, 12)
	index_size := read_u32(data, 16)
	if signature != 65 || version != 1 || count == 0 || second_count != count || tag != 10 {
		return table, .Unsupported_Header
	}
	if u64(index_size) != u64(count) * 4 || 20 + u64(index_size) + 10 > u64(len(data)) {
		return table, .Invalid_Index
	}

	encrypted_index := data[20:20 + int(index_size)]
	index := make([]u8, len(encrypted_index), context.temp_allocator)
	defer delete(index, context.temp_allocator)
	decrypt_cif_block(encrypted_index, index)

	text_header := 20 + int(index_size)
	if read_u16(data, text_header) != 1 || read_u32(data, text_header + 2) != 10 {
		return table, .Invalid_Text_Block
	}
	text_size := read_u32(data, text_header + 6)
	text_start := text_header + 10
	if text_size == 0 || u64(text_start) + u64(text_size) != u64(len(data)) {
		return table, .Invalid_Text_Block
	}
	table.text = make([]u8, int(text_size), allocator)
	decrypt_cif_block(data[text_start:], table.text)
	table.offsets = make([]u32, int(count), allocator)
	table.entries = make([dynamic]string, 0, int(count), allocator)

	previous_end := 0
	for entry_index in 0 ..< int(count) {
		offset := read_u32(index, entry_index * 4)
		table.offsets[entry_index] = offset
		start := int(offset)
		if start != previous_end || start >= len(table.text) {
			return Language_Table{}, .Invalid_Index
		}
		end := start
		for end < len(table.text) && table.text[end] != 0 { end += 1 }
		if end == len(table.text) { return Language_Table{}, .Invalid_String }
		append(&table.entries, string(table.text[start:end]))
		previous_end = end + 1
	}
	if previous_end != len(table.text) { return Language_Table{}, .Invalid_String }
	success = true
	return table, .None
}

language_table_entry :: proc(table: ^Language_Table, id: int) -> (string, bool) {
	if table == nil || id < 0 || id >= len(table.entries) { return "", false }
	return table.entries[id], true
}

destroy_language_table :: proc(table: ^Language_Table, allocator := context.allocator) {
	delete(table.entries)
	delete(table.offsets, allocator)
	delete(table.text, allocator)
	table^ = Language_Table{}
}
