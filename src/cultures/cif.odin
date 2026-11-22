package cultures

Cif_Error :: enum {
	None,
	Too_Short,
	Unsupported_Header,
	Invalid_Index,
	Invalid_Text_Block,
	Invalid_Line,
}

Cif_Line :: struct {
	kind: u8,
	text: string,
}

// Text slices refer to the decrypted text owned by Cif.
Cif :: struct {
	text:  []u8,
	lines: [dynamic]Cif_Line,
}

// Each encrypted CIF block independently starts with this substitution state.
decrypt_cif_block :: proc(encrypted, output: []u8) {
	assert(len(encrypted) == len(output))
	key: u8 = 71
	step: u8 = 126
	for value, i in encrypted {
		output[i] = (value - 1) ~ key
		key += step
		step += 33
	}
}

parse_cif :: proc(data: []u8, allocator := context.allocator) -> (Cif, Cif_Error) {
	cif := Cif{}
	if len(data) < 30 {
		return cif, .Too_Short
	}
	signature := read_u16(data, 0)
	version := read_u16(data, 2)
	line_count := read_u32(data, 4)
	second_line_count := read_u32(data, 8)
	tag := read_u32(data, 12)
	index_size := read_u32(data, 16)
	if signature != 65 || version != 1 || second_line_count != line_count || tag != 10 {
		return cif, .Unsupported_Header
	}
	if index_size != line_count * 4 || 20 + u64(index_size) + 10 > u64(len(data)) {
		return cif, .Invalid_Index
	}

	encrypted_index := data[20:20 + int(index_size)]
	index := make([]u8, len(encrypted_index), context.temp_allocator)
	decrypt_cif_block(encrypted_index, index)

	text_header := 20 + int(index_size)
	if read_u16(data, text_header) != 1 || read_u32(data, text_header + 2) != 10 {
		return cif, .Invalid_Text_Block
	}
	text_size := read_u32(data, text_header + 6)
	text_start := text_header + 10
	if u64(text_start) + u64(text_size) != u64(len(data)) {
		return cif, .Invalid_Text_Block
	}
	cif.text = make([]u8, int(text_size), allocator)
	decrypt_cif_block(data[text_start:], cif.text)
	cif.lines = make([dynamic]Cif_Line, 0, int(line_count), allocator)

	previous: i64 = -1
	for line_index in 0 ..< int(line_count) {
		offset := read_u32(index, line_index * 4)
		if i64(offset) <= previous || offset >= text_size {
			delete(cif.text)
			delete(cif.lines)
			return Cif{}, .Invalid_Index
		}
		previous = i64(offset)
		start := int(offset)
		end := start
		for end < len(cif.text) && cif.text[end] != 0 {
			end += 1
		}
		if end == len(cif.text) || end - start < 2 || cif.text[start] < 1 || cif.text[start] > 2 {
			delete(cif.text)
			delete(cif.lines)
			return Cif{}, .Invalid_Line
		}
		append(&cif.lines, Cif_Line{kind = cif.text[start], text = string(cif.text[start + 1:end])})
	}
	return cif, .None
}

destroy_cif :: proc(cif: ^Cif) {
	delete(cif.lines)
	delete(cif.text)
	cif^ = Cif{}
}
