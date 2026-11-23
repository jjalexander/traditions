package cultures

Map_Error :: enum {
	None,
	Too_Short,
	Unsupported_Version,
	Invalid_Dimensions,
	Missing_Terminator,
	Invalid_Chunk,
	Invalid_Layer_Header,
	Invalid_Layer_Size,
	Truncated_Layer,
	Layer_Overflow,
	Unused_Layer_Data,
	Invalid_Nall,
	Invalid_Name_Id,
	Placement_Out_Of_Bounds,
	Missing_Nall,
}

Map_Chunk :: struct {
	tag:     string,
	payload: []u8,
}

Cultures_Map :: struct {
	version:       u16,
	width, depth:  u16,
	chunks:        [dynamic]Map_Chunk,
	// Chunks, names, and footer borrow their bytes from the input map buffer.
	footer:        []u8,
}

Landscape_Placement :: struct {
	x, y:    u16,
	name_id: u16,
}

Landscape_Data :: struct {
	names:      [dynamic]string,
	placements: [dynamic]Landscape_Placement,
}

Map_Validation :: struct {
	layers:     int,
	placements: int,
}

parse_map :: proc(data: []u8, allocator := context.allocator) -> (Cultures_Map, Map_Error) {
	result: Cultures_Map
	success := false
	defer if !success {
		destroy_map(&result)
	}
	if len(data) < 14 {
		return Cultures_Map{}, .Too_Short
	}
	result.version = read_u16(data, 0)
	result.width = read_u16(data, 2)
	result.depth = read_u16(data, 4)
	if result.version != 11 && result.version != 12 {
		return Cultures_Map{}, .Unsupported_Version
	}
	if result.width == 0 || result.depth == 0 {
		return Cultures_Map{}, .Invalid_Dimensions
	}
	end := len(data) - 8
	if string(data[end:end + 4]) != "dne\x00" || read_u32(data, end + 4) != 0 {
		return Cultures_Map{}, .Missing_Terminator
	}
	result.chunks = make([dynamic]Map_Chunk, allocator)
	at := 6
	for at < end {
		if end - at < 8 {
			return Cultures_Map{}, .Invalid_Chunk
		}
		tag := string(data[at:at + 4])
		size := read_u32(data, at + 4)
		payload_at := at + 8
		next_at := u64(payload_at) + u64(size)
		if next_at > u64(end) {
			return Cultures_Map{}, .Invalid_Chunk
		}
		append(&result.chunks, Map_Chunk{tag = tag, payload = data[payload_at:int(next_at)]})
		at = int(next_at)
		// Version 12 has unframed bytes after cesx. Keep them opaque.
		if tag == "cesx" {
			result.footer = data[at:end]
			break
		}
	}
	success = true
	return result, .None
}

destroy_map :: proc(parsed: ^Cultures_Map) {
	delete(parsed.chunks)
	parsed^ = Cultures_Map{}
}

decode_map_layer :: proc(payload: []u8, allocator := context.allocator) -> ([]u8, Map_Error) {
	output: [dynamic]u8
	success := false
	defer if !success {
		delete(output)
	}
	if len(payload) < 21 || string(payload[:5]) != "\x01kcpX" {
		return nil, .Invalid_Layer_Header
	}
	unit := 0
	if payload[5] == '8' {
		unit = 1
	} else if payload[5] == '6' {
		unit = 2
	} else {
		return nil, .Invalid_Layer_Header
	}
	if string(payload[6:13]) != "elr\x00\x00\xee\xee" {
		return nil, .Invalid_Layer_Header
	}
	expected := read_u32(payload, 13)
	stored_size := read_u32(payload, 17)
	if u64(stored_size) != u64(len(payload) - 1) {
		return nil, .Invalid_Layer_Size
	}
	output = make([dynamic]u8, 0, int(expected), allocator)
	defer if success {
		output = nil
	}
	at := 21
	for at < len(payload) && len(output) < int(expected) {
		control := payload[at]
		at += 1
		count := int(control & 0x7f)
		if control & 0x80 != 0 {
			if unit > len(payload) - at {
				return nil, .Truncated_Layer
			}
			if count > (int(expected) - len(output)) / unit {
				return nil, .Layer_Overflow
			}
			for _ in 0 ..< count {
				append(&output, ..payload[at:at + unit])
			}
			at += unit
		} else {
			size := count * unit
			if size > len(payload) - at {
				return nil, .Truncated_Layer
			}
			if size > int(expected) - len(output) {
				return nil, .Layer_Overflow
			}
			append(&output, ..payload[at:at + size])
			at += size
		}
	}
	if len(output) != int(expected) {
		return nil, .Truncated_Layer
	}
	if at != len(payload) {
		return nil, .Unused_Layer_Data
	}
	success = true
	return output[:], .None
}

parse_nall :: proc(payload: []u8, allocator := context.allocator) -> (Landscape_Data, Map_Error) {
	landscape: Landscape_Data
	success := false
	defer if !success {
		destroy_landscape(&landscape)
	}
	if len(payload) < 4 {
		return Landscape_Data{}, .Invalid_Nall
	}
	name_count := read_u32(payload, 0)
	landscape.names = make([dynamic]string, allocator)
	landscape.placements = make([dynamic]Landscape_Placement, allocator)
	at := 4
	for _ in 0 ..< name_count {
		if at >= len(payload) {
			return Landscape_Data{}, .Invalid_Nall
		}
		size := int(payload[at])
		at += 1
		end := at + size
		if end >= len(payload) || payload[end] != 0 {
			return Landscape_Data{}, .Invalid_Nall
		}
		append(&landscape.names, string(payload[at:end]))
		at = end + 1
	}
	if len(payload) - at < 4 {
		return Landscape_Data{}, .Invalid_Nall
	}
	placement_count := read_u32(payload, at)
	at += 4
	end := u64(at) + u64(placement_count) * 6
	if end != u64(len(payload)) {
		return Landscape_Data{}, .Invalid_Nall
	}
	reserve(&landscape.placements, int(placement_count))
	for _ in 0 ..< placement_count {
		placement := Landscape_Placement{
			x = read_u16(payload, at),
			y = read_u16(payload, at + 2),
			name_id = read_u16(payload, at + 4),
		}
		if int(placement.name_id) >= len(landscape.names) {
			return Landscape_Data{}, .Invalid_Name_Id
		}
		append(&landscape.placements, placement)
		at += 6
	}
	success = true
	return landscape, .None
}

destroy_landscape :: proc(landscape: ^Landscape_Data) {
	delete(landscape.names)
	delete(landscape.placements)
	landscape^ = Landscape_Data{}
}

is_compressed_map_layer :: proc(payload: []u8) -> bool {
	return len(payload) >= 5 && string(payload[:5]) == "\x01kcpX"
}

// Returns value bytes per cell numerator and denominator for verified layer tags.
map_layer_size_rule :: proc(tag: string) -> (u64, u64, bool) {
	switch tag {
	case "iehm", "gilm", "oibm", "nocm":
		return 1, 4, true
	case "apem", "bpem", "pxem":
		return 1, 2, true
	case "sfgm", "2ocm":
		return 1, 1, true
	case "rtsm":
		return 2, 1, true
	}
	return 0, 0, false
}

validate_map :: proc(parsed: ^Cultures_Map, allocator := context.allocator) -> (Map_Validation, Map_Error) {
	validation: Map_Validation
	cells := u64(parsed.width) * u64(parsed.depth)
	for chunk in parsed.chunks {
		if !is_compressed_map_layer(chunk.payload) {
			continue
		}
		decoded, error := decode_map_layer(chunk.payload, allocator)
		if error != .None {
			return validation, error
		}
		numerator, denominator, known := map_layer_size_rule(chunk.tag)
		if known {
			expected := cells * numerator
			if expected % denominator != 0 || expected / denominator != u64(len(decoded)) {
				delete(decoded, allocator)
				return validation, .Invalid_Layer_Size
			}
		}
		validation.layers += 1
		delete(decoded, allocator)
	}
	for chunk in parsed.chunks {
		if chunk.tag != "nall" {
			continue
		}
		landscape, error := parse_nall(chunk.payload, context.temp_allocator)
		if error != .None {
			return validation, error
		}
		for placement in landscape.placements {
			if placement.x >= parsed.width || placement.y >= parsed.depth {
				destroy_landscape(&landscape)
				return validation, .Placement_Out_Of_Bounds
			}
		}
		validation.placements += len(landscape.placements)
		destroy_landscape(&landscape)
	}
	return validation, .None
}

// map_landscape_data decodes the map's NALL chunk without touching rendering, so
// corpus diagnostics can resolve landscape placements headlessly.
map_landscape_data :: proc(parsed: ^Cultures_Map, allocator := context.allocator) -> (Landscape_Data, Map_Error) {
	for chunk in parsed.chunks {
		if chunk.tag != "nall" { continue }
		return parse_nall(chunk.payload, allocator)
	}
	return Landscape_Data{}, .Missing_Nall
}
