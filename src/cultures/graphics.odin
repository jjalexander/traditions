package cultures

import "core:slice"

Graphics_Error :: enum {
	None,
	Too_Short,
	Unsupported_Header,
	Invalid_Bounds,
	Invalid_Stride,
	Missing_Palette,
	Truncated_Run,
	Run_Overflow,
	Unused_Data,
	Invalid_Block,
	Invalid_Directory,
	Invalid_Flags,
	Invalid_Dimensions,
	Invalid_Rows,
	Invalid_Row_Entry,
	Trailing_Data,
}

Rgb :: struct {
	r, g, b: u8,
}

Pcx_Image :: struct {
	width, height, stride: int,
	pixels:              []u8,
	palette:             [256]Rgb,
}

parse_pcx :: proc(data: []u8, allocator := context.allocator) -> (image: Pcx_Image, error: Graphics_Error) {
	if len(data) < 128 + 1 + 768 {
		return image, .Too_Short
	}
	if data[0] != 10 || data[1] != 5 || data[2] != 1 || data[3] != 8 || data[65] != 1 {
		return image, .Unsupported_Header
	}
	xmin, ymin := read_u16(data, 4), read_u16(data, 6)
	xmax, ymax := read_u16(data, 8), read_u16(data, 10)
	if xmax < xmin || ymax < ymin {
		return image, .Invalid_Bounds
	}
	image.width = int(xmax - xmin) + 1
	image.height = int(ymax - ymin) + 1
	image.stride = int(read_u16(data, 66))
	if image.stride < image.width {
		return Pcx_Image{}, .Invalid_Stride
	}
	palette_at := len(data) - 769
	if data[palette_at] != 12 {
		return Pcx_Image{}, .Missing_Palette
	}
	for i in 0 ..< 256 {
		at := palette_at + 1 + i * 3
		image.palette[i] = Rgb{data[at], data[at + 1], data[at + 2]}
	}

	expected := image.stride * image.height
	decoded := make([dynamic]u8, 0, expected, context.temp_allocator)
	defer delete(decoded)
	at := 128
	for at < palette_at && len(decoded) < expected {
		control := data[at]
		at += 1
		if control & 0xc0 == 0xc0 {
			count := int(control & 0x3f)
			if at >= palette_at {
				return Pcx_Image{}, .Truncated_Run
			}
			for _ in 0 ..< count {
				append(&decoded, data[at])
			}
			at += 1
		} else {
			append(&decoded, control)
		}
		if len(decoded) > expected {
			return Pcx_Image{}, .Run_Overflow
		}
	}
	if len(decoded) != expected {
		return Pcx_Image{}, .Truncated_Run
	}
	if at != palette_at {
		return Pcx_Image{}, .Unused_Data
	}
	image.pixels = make([]u8, image.width * image.height, allocator)
	for y in 0 ..< image.height {
		copy(image.pixels[y * image.width:(y + 1) * image.width], decoded[y * image.stride:y * image.stride + image.width])
	}
	return image, .None
}

destroy_pcx :: proc(image: ^Pcx_Image, allocator := context.allocator) {
	delete(image.pixels, allocator)
	image^ = Pcx_Image{}
}

pcx_rgb :: proc(image: ^Pcx_Image, x, y: int) -> (Rgb, bool) {
	if x < 0 || y < 0 || x >= image.width || y >= image.height {
		return Rgb{}, false
	}
	return image.palette[image.pixels[y * image.width + x]], true
}

Bitmap_Record :: struct {
	encoding:           u32,
	hotspot_x, hotspot_y: i32,
	width, height:      u32,
	row_offset:         u32,
	reserved:           u32,
}

Sprite :: struct {
	encoding:             u32,
	hotspot_x, hotspot_y: i32,
	width, height:        int,
	row_offset:           u32,
	reserved:             u32,
	pixels:               []u8,
	// Encoding three distinguishes explicit black/index-zero pixels from
	// transparent index-255 runs and unwritten trailing pixels.
	coverage:             []u8,
}

// The original 32-bit masked path halves each covered destination RGB channel.
// Decoded encoding-two pixels carry coverage only: zero skips a pixel and every
// nonzero value denotes the same 50% coverage. Other encodings are not masks.
bmd_masked_shadow_alpha :: proc(sprite: ^Sprite, source: u8) -> (alpha: u8, masked: bool) {
	if sprite == nil || sprite.encoding != 2 {
		return 0, false
	}
	if source == 0 {
		return 0, true
	}
	return 128, true
}

Bmd_File :: struct {
	version:                u32,
	compressed_size:        u32,
	row_count:              u32,
	// Header offset 4: the bob number of the first record. The original subtracts
	// it before every lookup (0x484760, 0x487af0); only base_charakter_2_packed
	// has a nonzero one (2800).
	first_bob:              u32,
	unknown_24, unknown_28: u32,
	row_entries:            []u32,
	sprites:                [dynamic]Sprite,
}

// bmd_bob resolves an animation bob to its record. As in the original (0x484760,
// 0x487af0), a bob outside the library or an encoding-0 placeholder is no sprite.
bmd_bob :: proc(library: ^Bmd_File, bob: int) -> (^Sprite, bool) {
	if library == nil { return nil, false }
	index := bob - int(library.first_bob)
	if index < 0 || index >= len(library.sprites) { return nil, false }
	sprite := &library.sprites[index]
	if sprite.encoding == 0 || sprite.width <= 0 || sprite.height <= 0 { return nil, false }
	return sprite, true
}

// bmd_bob_in_range reports whether a bob falls inside the library's records,
// whatever the record holds.
bmd_bob_in_range :: proc(library: ^Bmd_File, bob: int) -> bool {
	if library == nil { return false }
	index := bob - int(library.first_bob)
	return index >= 0 && index < len(library.sprites)
}

read_bitmap_record :: proc(data: []u8, at: int) -> Bitmap_Record {
	return Bitmap_Record{
		encoding = read_u32(data, at),
		hotspot_x = i32(read_u32(data, at + 4)),
		hotspot_y = i32(read_u32(data, at + 8)),
		width = read_u32(data, at + 12),
		height = read_u32(data, at + 16),
		row_offset = read_u32(data, at + 20),
		reserved = read_u32(data, at + 24),
	}
}

// Decodes a sparse row prefix. FNT permits sharing an encoded suffix, so its caller
// intentionally ignores consumed; BMD requires consumed to equal the bounded row size.
decode_sparse_row :: proc(payload: []u8, output: []u8) -> (consumed: int, error: Graphics_Error) {
	at, x := 0, 0
	for at < len(payload) {
		control := payload[at]
		at += 1
		if control == 0 {
			break
		}
		count := int(control & 0x7f)
		if count > len(output) - x {
			return at, .Run_Overflow
		}
		if control & 0x80 != 0 {
			x += count
		} else {
			if count > len(payload) - at {
				return at, .Truncated_Run
			}
			copy(output[x:x + count], payload[at:at + count])
			at += count
			x += count
		}
	}
	return at, .None
}

// Encoding two is the masked drawing format. Unlike encoding three, a control
// has no following value byte: bit seven skips a run, while a clear bit seven
// shades a run. The original blitters demonstrate this at 0x485cf7-0x485d2c.
decode_masked_row :: proc(payload: []u8, output: []u8) -> Graphics_Error {
	at, x := 0, 0
	for at < len(payload) {
		control := payload[at]
		at += 1
		if control == 0 {
			break
		}
		count := int(control & 0x7f)
		if count > len(output) - x {
			return .Run_Overflow
		}
		if control & 0x80 == 0 {
			for _ in 0 ..< count {
				output[x] = 1
				x += 1
			}
		} else {
			x += count
		}
	}
	if at != len(payload) {
		return .Unused_Data
	}
	return .None
}

decode_count_value_row :: proc(payload: []u8, output: []u8, coverage: []u8 = nil) -> Graphics_Error {
	if len(coverage) != 0 && len(coverage) != len(output) {
		return .Invalid_Stride
	}
	at, x := 0, 0
	for at < len(payload) {
		control := payload[at]
		at += 1
		if control == 0 {
			break
		}
		if at >= len(payload) {
			return .Truncated_Run
		}
		value := payload[at]
		at += 1
		count := int(control & 0x7f)
		if count > len(output) - x {
			return .Run_Overflow
		}
		for _ in 0 ..< count {
			output[x] = value
			if len(coverage) != 0 && value != 255 {
				coverage[x] = 1
			}
			x += 1
		}
	}
	if at != len(payload) {
		return .Unused_Data
	}
	return .None
}

parse_bmd :: proc(data: []u8, allocator := context.allocator) -> (Bmd_File, Graphics_Error) {
	library: Bmd_File
	success := false
	defer if !success {
		destroy_bmd(&library, allocator)
	}
	if len(data) == 32 {
		if read_u32(data, 0) != 25 {
			return library, .Unsupported_Header
		}
		for at in 4 ..< 32 {
			if data[at] != 0 {
				return Bmd_File{}, .Unsupported_Header
			}
		}
		library.version = 25
		success = true
		return library, .None
	}
	if len(data) < 56 {
		return library, .Too_Short
	}
	library.version = read_u32(data, 0)
	library.first_bob = read_u32(data, 4)
	count := read_u32(data, 8)
	library.compressed_size = read_u32(data, 12)
	library.row_count = read_u32(data, 16)
	second_row_count := read_u32(data, 20)
	library.unknown_24 = read_u32(data, 24)
	library.unknown_28 = read_u32(data, 28)
	directory_size := read_u32(data, 36)
	if library.version != 25 || read_u32(data, 32) != 10 {
		return Bmd_File{}, .Unsupported_Header
	}
	if u64(directory_size) != u64(count) * 28 {
		return Bmd_File{}, .Invalid_Directory
	}
	directory_end := u64(40) + u64(directory_size)
	if directory_end + 16 > u64(len(data)) {
		return Bmd_File{}, .Too_Short
	}

	records := make([dynamic]Bitmap_Record, 0, int(count), context.temp_allocator)
	defer delete(records)
	for i in 0 ..< int(count) {
		record := read_bitmap_record(data, 40 + i * 28)
		if record.reserved != 0 {
			return Bmd_File{}, .Invalid_Flags
		}
		if record.encoding == 0 {
			if record.width != 0 || record.height != 0 || record.row_offset != 0 {
				return Bmd_File{}, .Invalid_Dimensions
			}
		} else if record.encoding > 3 || record.width == 0 || record.height == 0 {
			return Bmd_File{}, .Invalid_Dimensions
		}
		append(&records, record)
	}
	sorted_records := make([]Bitmap_Record, len(records), context.temp_allocator)
	defer delete(sorted_records, context.temp_allocator)
	copy(sorted_records, records[:])
	slice.sort_by(sorted_records, proc(a, b: Bitmap_Record) -> bool {
		return a.row_offset < b.row_offset
	})
	next_row: u64
	for record in sorted_records {
		if record.encoding == 0 {
			continue
		}
		if u64(record.row_offset) != next_row {
			return Bmd_File{}, .Invalid_Rows
		}
		next_row += u64(record.height)
	}
	if next_row != u64(library.row_count) || second_row_count != library.row_count {
		return Bmd_File{}, .Invalid_Rows
	}

	at := int(directory_end)
	if read_u32(data, at) != 10 || read_u32(data, at + 4) != library.compressed_size {
		return Bmd_File{}, .Invalid_Block
	}
	data_start := at + 8
	table_header := u64(data_start) + u64(library.compressed_size)
	if table_header + 8 > u64(len(data)) {
		return Bmd_File{}, .Too_Short
	}
	table_at := int(table_header)
	if read_u32(data, table_at) != 10 || u64(read_u32(data, table_at + 4)) != u64(library.row_count) * 4 {
		return Bmd_File{}, .Invalid_Block
	}
	table_start := table_at + 8
	if u64(table_start) + u64(library.row_count) * 4 != u64(len(data)) {
		return Bmd_File{}, .Trailing_Data
	}
	library.row_entries = make([]u32, int(library.row_count), allocator)
	positions := make([dynamic]int, 0, int(library.row_count) + 1, context.temp_allocator)
	defer delete(positions)
	append(&positions, int(library.compressed_size))
	for _, i in library.row_entries {
		entry := read_u32(data, table_start + i * 4)
		library.row_entries[i] = entry
		offset := entry & 0x3fffff
		if entry != 0xffffffff && offset == 0x3fffff {
			return Bmd_File{}, .Invalid_Row_Entry
		}
		if entry != 0xffffffff {
			if offset > library.compressed_size {
				return Bmd_File{}, .Invalid_Row_Entry
			}
			append(&positions, int(offset))
		}
	}
	slice.sort(positions[:])
	if positions[0] != 0 || positions[len(positions) - 1] != int(library.compressed_size) {
		return Bmd_File{}, .Invalid_Row_Entry
	}

	library.sprites = make([dynamic]Sprite, 0, int(count), allocator)
	for record in records {
		sprite := Sprite{
			encoding = record.encoding,
			hotspot_x = record.hotspot_x,
			hotspot_y = record.hotspot_y,
			width = int(record.width),
			height = int(record.height),
			row_offset = record.row_offset,
			reserved = record.reserved,
		}
		append(&library.sprites, sprite)
		if record.encoding != 0 {
			sprite.pixels = make([]u8, int(record.width) * int(record.height), allocator)
			library.sprites[len(library.sprites) - 1].pixels = sprite.pixels
			if record.encoding == 3 {
				sprite.coverage = make([]u8, len(sprite.pixels), allocator)
				library.sprites[len(library.sprites) - 1].coverage = sprite.coverage
			}
			for y in 0 ..< int(record.height) {
				row_index := int(record.row_offset) + y
				entry := library.row_entries[row_index]
				if entry == 0xffffffff {
					// The original row loop advances without touching the destination.
					continue
				}
				// Bits 22..31 are the destination-x origin used by the original
				// blitters (for example 0x485763-0x48576c), not a row length or
				// remap flag. Bits 0..21 select the compressed row.
				pixel_origin := int(entry >> 22)
				if pixel_origin > sprite.width {
					return Bmd_File{}, .Run_Overflow
				}
				row := sprite.pixels[y * sprite.width + pixel_origin:(y + 1) * sprite.width]
				coverage_row: []u8
				if record.encoding == 3 {
					coverage_row = sprite.coverage[y * sprite.width + pixel_origin:(y + 1) * sprite.width]
				}
				start := int(entry & 0x3fffff)
				if start >= int(library.compressed_size) {
					return Bmd_File{}, .Invalid_Row_Entry
				}
				end := int(library.compressed_size)
				for position in positions {
					if position > start {
						end = position
						break
					}
				}
				payload := data[data_start + start:data_start + end]
				if record.encoding == 1 {
					consumed, row_error := decode_sparse_row(payload, row)
					if row_error != .None {
						return Bmd_File{}, row_error
					}
					if consumed != len(payload) {
						return Bmd_File{}, .Unused_Data
					}
				} else if record.encoding == 2 {
					row_error := decode_masked_row(payload, row)
					if row_error != .None {
						return Bmd_File{}, row_error
					}
				} else {
					row_error := decode_count_value_row(payload, row, coverage_row)
					if row_error != .None {
						return Bmd_File{}, row_error
					}
				}
			}
		}
	}
	success = true
	return library, .None
}

destroy_bmd :: proc(library: ^Bmd_File, allocator := context.allocator) {
	for sprite in library.sprites {
		delete(sprite.pixels, allocator)
		delete(sprite.coverage, allocator)
	}
	delete(library.sprites)
	delete(library.row_entries, allocator)
	library^ = Bmd_File{}
}

sprite_pixel :: proc(sprite: ^Sprite, x, y: int) -> (u8, bool) {
	if x < 0 || y < 0 || x >= sprite.width || y >= sprite.height {
		return 0, false
	}
	return sprite.pixels[y * sprite.width + x], true
}

Font_Glyph :: struct {
	code:                 int,
	encoding:             u32,
	hotspot_x, hotspot_y: i32,
	width, height:        int,
	row_offset:           u32,
	pixels:               []u8,
}

Fnt_File :: struct {
	glyph_count, line_height: int,
	compressed_size:          u32,
	row_count:                u32,
	logical_row_count:        u32,
	unknown_32, unknown_36:   u32,
	row_entries:              []u32,
	glyphs:                   [dynamic]Font_Glyph,
}

parse_fnt :: proc(data: []u8, allocator := context.allocator) -> (Fnt_File, Graphics_Error) {
	font: Fnt_File
	success := false
	defer if !success {
		destroy_fnt(&font, allocator)
	}
	if len(data) < 56 {
		return font, .Too_Short
	}
	header_size := read_u32(data, 0)
	packed_metrics := read_u32(data, 4)
	version := read_u32(data, 8)
	reserved := read_u32(data, 12)
	glyph_slots := read_u32(data, 16)
	font.compressed_size = read_u32(data, 20)
	font.row_count = read_u32(data, 24)
	font.logical_row_count = read_u32(data, 28)
	font.unknown_32 = read_u32(data, 32)
	font.unknown_36 = read_u32(data, 36)
	font.glyph_count = int(packed_metrics & 0xffff)
	font.line_height = int(packed_metrics >> 16)
	if header_size != 40 || version != 25 || reserved != 0 {
		return Fnt_File{}, .Unsupported_Header
	}
	if read_u32(data, 40) != 10 || u64(read_u32(data, 44)) != u64(glyph_slots) * 28 {
		return Fnt_File{}, .Invalid_Block
	}
	directory_end := u64(48) + u64(glyph_slots) * 28
	if directory_end + 16 > u64(len(data)) {
		return Fnt_File{}, .Too_Short
	}

	records := make([dynamic]Bitmap_Record, 0, int(glyph_slots), context.temp_allocator)
	defer delete(records)
	height_sum: u64
	for code in 0 ..< int(glyph_slots) {
		record := read_bitmap_record(data, 48 + code * 28)
		if record.reserved != 0 {
			return Fnt_File{}, .Invalid_Flags
		}
		if record.encoding == 0 {
			if record.width != 0 || record.height != 0 || record.row_offset != 0 {
				return Fnt_File{}, .Invalid_Dimensions
			}
		} else if record.encoding != 1 || record.width == 0 || record.height == 0 {
			return Fnt_File{}, .Invalid_Dimensions
		} else {
			height_sum += u64(record.height)
		}
		append(&records, record)
	}
	if height_sum != u64(font.logical_row_count) {
		return Fnt_File{}, .Invalid_Rows
	}
	sorted_records := make([]Bitmap_Record, len(records), context.temp_allocator)
	defer delete(sorted_records, context.temp_allocator)
	copy(sorted_records, records[:])
	slice.sort_by(sorted_records, proc(a, b: Bitmap_Record) -> bool {
		return a.row_offset < b.row_offset
	})
	covered: u64
	for record in sorted_records {
		if record.encoding == 0 {
			continue
		}
		start := u64(record.row_offset)
		if start > covered {
			return Fnt_File{}, .Invalid_Rows
		}
		end := start + u64(record.height)
		if end > covered {
			covered = end
		}
	}
	if covered != u64(font.row_count) {
		return Fnt_File{}, .Invalid_Rows
	}

	at := int(directory_end)
	if read_u32(data, at) != 10 || read_u32(data, at + 4) != font.compressed_size {
		return Fnt_File{}, .Invalid_Block
	}
	data_start := at + 8
	table_header := u64(data_start) + u64(font.compressed_size)
	if table_header + 8 > u64(len(data)) {
		return Fnt_File{}, .Too_Short
	}
	table_at := int(table_header)
	if read_u32(data, table_at) != 10 || u64(read_u32(data, table_at + 4)) != u64(font.row_count) * 4 {
		return Fnt_File{}, .Invalid_Block
	}
	table_start := table_at + 8
	if u64(table_start) + u64(font.row_count) * 4 != u64(len(data)) {
		return Fnt_File{}, .Trailing_Data
	}
	font.row_entries = make([]u32, int(font.row_count), allocator)
	for i in 0 ..< int(font.row_count) {
		entry := read_u32(data, table_start + i * 4)
		font.row_entries[i] = entry
		offset := entry & 0x3fffff
		if (entry != 0xffffffff && offset == 0x3fffff) || (entry != 0xffffffff && offset > font.compressed_size) {
			return Fnt_File{}, .Invalid_Row_Entry
		}
	}

	font.glyphs = make([dynamic]Font_Glyph, 0, int(glyph_slots), allocator)
	for record, code in records {
		glyph := Font_Glyph{
			code = code,
			encoding = record.encoding,
			hotspot_x = record.hotspot_x,
			hotspot_y = record.hotspot_y,
			width = int(record.width),
			height = int(record.height),
			row_offset = record.row_offset,
		}
		append(&font.glyphs, glyph)
		if record.encoding != 0 {
			glyph.pixels = make([]u8, int(record.width) * int(record.height), allocator)
			font.glyphs[len(font.glyphs) - 1].pixels = glyph.pixels
			for y in 0 ..< int(record.height) {
				row_index := int(record.row_offset) + y
				if row_index >= len(font.row_entries) {
					return Fnt_File{}, .Invalid_Rows
				}
				entry := font.row_entries[row_index]
				if entry == 0xffffffff {
					continue
				}
				pixel_origin := int(entry >> 22)
				if pixel_origin > glyph.width {
					return Fnt_File{}, .Run_Overflow
				}
				row := glyph.pixels[y * glyph.width + pixel_origin:(y + 1) * glyph.width]
				start := int(entry & 0x3fffff)
				if start >= int(font.compressed_size) {
					return Fnt_File{}, .Invalid_Row_Entry
				}
				payload := data[data_start + start:data_start + int(font.compressed_size)]
				_, row_error := decode_sparse_row(payload, row)
				if row_error != .None {
					return Fnt_File{}, row_error
				}
			}
		}
	}
	success = true
	return font, .None
}

destroy_fnt :: proc(font: ^Fnt_File, allocator := context.allocator) {
	for glyph in font.glyphs {
		delete(glyph.pixels, allocator)
	}
	delete(font.glyphs)
	delete(font.row_entries, allocator)
	font^ = Fnt_File{}
}

font_glyph :: proc(font: ^Fnt_File, code: int) -> (^Font_Glyph, bool) {
	if code < 0 || code >= len(font.glyphs) {
		return nil, false
	}
	return &font.glyphs[code], true
}
