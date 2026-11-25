package cultures

import "core:testing"

make_pcx_fixture :: proc(width, height, stride: int, image_data: []u8, padding := 0, allocator := context.allocator) -> [dynamic]u8 {
	buffer := make([dynamic]u8, 0, 128 + len(image_data) + padding + 769, allocator)
	for _ in 0 ..< 128 {
		append(&buffer, 0)
	}
	buffer[0], buffer[1], buffer[2], buffer[3] = 10, 5, 1, 8
	buffer[65] = 1
	buffer[8] = u8(width - 1)
	buffer[9] = u8((width - 1) >> 8)
	buffer[10] = u8(height - 1)
	buffer[11] = u8((height - 1) >> 8)
	buffer[66] = u8(stride)
	buffer[67] = u8(stride >> 8)
	append(&buffer, ..image_data)
	for _ in 0 ..< padding {
		append(&buffer, 0)
	}
	append(&buffer, 12)
	for i in 0 ..< 768 {
		append(&buffer, u8(i & 0xff))
	}
	return buffer
}

make_bmd_fixture :: proc(records: []Bitmap_Record, row_data: []u8, entries: []u32, allocator := context.allocator) -> [dynamic]u8 {
	buffer: [dynamic]u8
	append_u32(&buffer, 25)
	append_u32(&buffer, 0)
	append_u32(&buffer, u32(len(records)))
	append_u32(&buffer, u32(len(row_data)))
	append_u32(&buffer, u32(len(entries)))
	append_u32(&buffer, u32(len(entries)))
	append_u32(&buffer, 0)
	append_u32(&buffer, 0)
	append_u32(&buffer, 10)
	append_u32(&buffer, u32(len(records) * 28))
	for record in records {
		append_u32(&buffer, record.encoding)
		append_u32(&buffer, u32(record.hotspot_x))
		append_u32(&buffer, u32(record.hotspot_y))
		append_u32(&buffer, record.width)
		append_u32(&buffer, record.height)
		append_u32(&buffer, record.row_offset)
		append_u32(&buffer, record.reserved)
	}
	append_u32(&buffer, 10)
	append_u32(&buffer, u32(len(row_data)))
	append(&buffer, ..row_data)
	append_u32(&buffer, 10)
	append_u32(&buffer, u32(len(entries) * 4))
	for entry in entries {
		append_u32(&buffer, entry)
	}
	return buffer
}

make_fnt_fixture :: proc(records: []Bitmap_Record, row_data: []u8, entries: []u32, line_height: u32 = 12, allocator := context.allocator) -> [dynamic]u8 {
	logical_rows: u32
	glyph_count: u32
	for record in records {
		logical_rows += record.height
		if record.encoding != 0 {
			glyph_count += 1
		}
	}
	buffer: [dynamic]u8
	append_u32(&buffer, 40)
	append_u32(&buffer, glyph_count | line_height << 16)
	append_u32(&buffer, 25)
	append_u32(&buffer, 0)
	append_u32(&buffer, u32(len(records)))
	append_u32(&buffer, u32(len(row_data)))
	append_u32(&buffer, u32(len(entries)))
	append_u32(&buffer, logical_rows)
	append_u32(&buffer, 0)
	append_u32(&buffer, 0)
	append_u32(&buffer, 10)
	append_u32(&buffer, u32(len(records) * 28))
	for record in records {
		append_u32(&buffer, record.encoding)
		append_u32(&buffer, u32(record.hotspot_x))
		append_u32(&buffer, u32(record.hotspot_y))
		append_u32(&buffer, record.width)
		append_u32(&buffer, record.height)
		append_u32(&buffer, record.row_offset)
		append_u32(&buffer, record.reserved)
	}
	append_u32(&buffer, 10)
	append_u32(&buffer, u32(len(row_data)))
	append(&buffer, ..row_data)
	append_u32(&buffer, 10)
	append_u32(&buffer, u32(len(entries) * 4))
	for entry in entries {
		append_u32(&buffer, entry)
	}
	return buffer
}

expect_bytes :: proc(t: ^testing.T, actual, expected: []u8) {
	testing.expect_value(t, len(actual), len(expected))
	if len(actual) == len(expected) {
		for value, i in expected {
			testing.expect_value(t, actual[i], value)
		}
	}
}

@(test)
pcx_decodes_literals_runs_padding_and_palette :: proc(t: ^testing.T) {
	data := make_pcx_fixture(2, 2, 3, []u8{1, 0xc2, 2, 3, 0xc2, 4})
	defer delete(data)
	image, error := parse_pcx(data[:])
	defer destroy_pcx(&image)
	testing.expect_value(t, error, Graphics_Error.None)
	testing.expect_value(t, image.width, 2)
	testing.expect_value(t, image.height, 2)
	testing.expect_value(t, image.stride, 3)
	expect_bytes(t, image.pixels, []u8{1, 2, 3, 4})
	rgb, ok := pcx_rgb(&image, 1, 0)
	testing.expect(t, ok)
	testing.expect_value(t, rgb, Rgb{6, 7, 8})
	_, ok = pcx_rgb(&image, 2, 0)
	testing.expect(t, !ok)
}

@(test)
pcx_keeps_literal_bytes_below_run_marker :: proc(t: ^testing.T) {
	data := make_pcx_fixture(3, 1, 3, []u8{0, 0xbf, 0xc1, 0xff})
	defer delete(data)
	image, error := parse_pcx(data[:])
	defer destroy_pcx(&image)
	testing.expect_value(t, error, Graphics_Error.None)
	expect_bytes(t, image.pixels, []u8{0, 0xbf, 0xff})
}

@(test)
pcx_rejects_truncated_overlong_and_unused_data :: proc(t: ^testing.T) {
	truncated := make_pcx_fixture(2, 1, 2, []u8{0xc2})
	image, error := parse_pcx(truncated[:])
	testing.expect_value(t, error, Graphics_Error.Truncated_Run)
	delete(truncated)

	overlong := make_pcx_fixture(1, 1, 1, []u8{0xc2, 1})
	image, error = parse_pcx(overlong[:])
	testing.expect_value(t, error, Graphics_Error.Run_Overflow)
	delete(overlong)

	unused := make_pcx_fixture(1, 1, 1, []u8{1}, padding = 1)
	image, error = parse_pcx(unused[:])
	testing.expect_value(t, error, Graphics_Error.Unused_Data)
	delete(unused)
}

@(test)
pcx_rejects_bad_stride_palette_and_bounds :: proc(t: ^testing.T) {
	short_stride := make_pcx_fixture(2, 1, 2, []u8{1, 2})
	short_stride[66] = 1
	image, error := parse_pcx(short_stride[:])
	testing.expect_value(t, error, Graphics_Error.Invalid_Stride)
	delete(short_stride)

	bad_palette := make_pcx_fixture(1, 1, 1, []u8{1})
	bad_palette[len(bad_palette) - 769] = 0
	image, error = parse_pcx(bad_palette[:])
	testing.expect_value(t, error, Graphics_Error.Missing_Palette)
	delete(bad_palette)

	reversed := make_pcx_fixture(1, 1, 1, []u8{1})
	reversed[4], reversed[8] = 1, 0
	image, error = parse_pcx(reversed[:])
	testing.expect_value(t, error, Graphics_Error.Invalid_Bounds)
	delete(reversed)
}

@(test)
bmd_decodes_sparse_runs_row_origins_and_empty_rows :: proc(t: ^testing.T) {
	records := []Bitmap_Record{{encoding = 1, hotspot_x = -2, hotspot_y = -3, width = 5, height = 2}}
	data := make_bmd_fixture(records, []u8{0x81, 2, 'a', 'b', 0}, []u32{1 << 22, 0xffffffff})
	defer delete(data)
	library, error := parse_bmd(data[:])
	defer destroy_bmd(&library)
	testing.expect_value(t, error, Graphics_Error.None)
	testing.expect_value(t, len(library.sprites), 1)
	if len(library.sprites) == 1 {
		testing.expect_value(t, library.sprites[0].hotspot_x, i32(-2))
		testing.expect_value(t, library.sprites[0].hotspot_y, i32(-3))
		expect_bytes(t, library.sprites[0].pixels, []u8{0, 0, 'a', 'b', 0, 0, 0, 0, 0, 0})
		pixel, ok := sprite_pixel(&library.sprites[0], 2, 0)
		testing.expect(t, ok)
		testing.expect_value(t, pixel, u8('a'))
	}
}

@(test)
bmd_decodes_masked_and_count_value_encodings_in_directory_order :: proc(t: ^testing.T) {
	records := []Bitmap_Record{
		{encoding = 2, width = 6, height = 1, row_offset = 0},
		{encoding = 3, width = 6, height = 1, row_offset = 1},
	}
	data := make_bmd_fixture(records, []u8{0x82, 2, 0, 2, 5, 1, 6, 0}, []u32{1 << 22, (2 << 22) | 3})
	defer delete(data)
	library, error := parse_bmd(data[:])
	defer destroy_bmd(&library)
	testing.expect_value(t, error, Graphics_Error.None)
	if len(library.sprites) == 2 {
		expect_bytes(t, library.sprites[0].pixels, []u8{0, 0, 0, 1, 1, 0})
		expect_bytes(t, library.sprites[1].pixels, []u8{0, 0, 5, 5, 6, 0})
		testing.expect_value(t, len(library.sprites[0].coverage), 0)
		expect_bytes(t, library.sprites[1].coverage, []u8{0, 0, 1, 1, 1, 0})
	}
}

@(test)
bmd_encoding_three_preserves_black_transparency_and_empty_rows :: proc(t: ^testing.T) {
	records := []Bitmap_Record{{encoding = 3, width = 6, height = 2}}
	data := make_bmd_fixture(records, []u8{2, 0, 2, 255, 1, 7, 0}, []u32{0, 0xffffffff})
	defer delete(data)
	library, error := parse_bmd(data[:])
	defer destroy_bmd(&library)
	testing.expect_value(t, error, Graphics_Error.None)
	if len(library.sprites) == 1 {
		expected_pixels := []u8{0, 0, 255, 255, 7, 0, 0, 0, 0, 0, 0, 0}
		expected_coverage := []u8{1, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0}
		expect_bytes(t, library.sprites[0].pixels, expected_pixels)
		expect_bytes(t, library.sprites[0].coverage, expected_coverage)
	}
}

@(test)
bmd_32bit_shadow_coverage_uses_nonzero_decoded_pixels :: proc(t: ^testing.T) {
	mask := Sprite{encoding = 2}
	sources := []u8{1, 127, 128, 129, 138, 159, 255}
	for source in sources {
		alpha, masked := bmd_masked_shadow_alpha(&mask, source)
		testing.expect(t, masked)
		testing.expect_value(t, alpha, u8(128))
	}
	alpha, masked := bmd_masked_shadow_alpha(&mask, 0)
	testing.expect(t, masked)
	testing.expect_value(t, alpha, u8(0))
	encodings := []u32{0, 1, 3}
	for encoding in encodings {
		other := Sprite{encoding = encoding}
		alpha, masked = bmd_masked_shadow_alpha(&other, 255)
		testing.expect(t, !masked)
		testing.expect_value(t, alpha, u8(0))
	}
	alpha, masked = bmd_masked_shadow_alpha(nil, 255)
	testing.expect(t, !masked)
	testing.expect_value(t, alpha, u8(0))
}

@(test)
bmd_handles_backward_duplicate_offsets_and_placeholders :: proc(t: ^testing.T) {
	records := []Bitmap_Record{{encoding = 1, width = 2, height = 2}}
	data := make_bmd_fixture(records, []u8{1, 'b', 0, 1, 'a', 0}, []u32{3, 0})
	library, error := parse_bmd(data[:])
	testing.expect_value(t, error, Graphics_Error.None)
	if len(library.sprites) == 1 {
		expect_bytes(t, library.sprites[0].pixels, []u8{'a', 0, 'b', 0})
	}
	destroy_bmd(&library)
	delete(data)

	empty_data := make_bmd_fixture([]Bitmap_Record{{}}, []u8{}, []u32{})
	library, error = parse_bmd(empty_data[:])
	defer destroy_bmd(&library)
	defer delete(empty_data)
	testing.expect_value(t, error, Graphics_Error.None)
	testing.expect_value(t, len(library.sprites), 1)
	if len(library.sprites) == 1 {
		testing.expect_value(t, len(library.sprites[0].pixels), 0)
	}
}

@(test)
bmd_rejects_invalid_intervals_width_and_row_origin_overruns :: proc(t: ^testing.T) {
	bad_interval := make_bmd_fixture([]Bitmap_Record{{encoding = 1, width = 1, height = 1, row_offset = 1}}, []u8{1, 'a', 0}, []u32{0})
	_, error := parse_bmd(bad_interval[:])
	testing.expect_value(t, error, Graphics_Error.Invalid_Rows)
	delete(bad_interval)

	overrun := make_bmd_fixture([]Bitmap_Record{{encoding = 1, width = 1, height = 1}}, []u8{2, 'a', 'b', 0}, []u32{0})
	_, error = parse_bmd(overrun[:])
	testing.expect_value(t, error, Graphics_Error.Run_Overflow)
	delete(overrun)

	bad_origin := make_bmd_fixture([]Bitmap_Record{{encoding = 1, width = 1, height = 1}}, []u8{1, 'a', 0}, []u32{2 << 22})
	_, error = parse_bmd(bad_origin[:])
	testing.expect_value(t, error, Graphics_Error.Run_Overflow)
	delete(bad_origin)
}

@(test)
bmd_rejects_truncated_runs_and_trailing_data :: proc(t: ^testing.T) {
	truncated := make_bmd_fixture([]Bitmap_Record{{encoding = 3, width = 1, height = 1}}, []u8{1}, []u32{0})
	_, error := parse_bmd(truncated[:])
	testing.expect_value(t, error, Graphics_Error.Truncated_Run)
	delete(truncated)

	trailing := make_bmd_fixture([]Bitmap_Record{{encoding = 1, width = 1, height = 1}}, []u8{0}, []u32{0})
	append(&trailing, 0)
	_, error = parse_bmd(trailing[:])
	testing.expect_value(t, error, Graphics_Error.Trailing_Data)
	delete(trailing)
}

@(test)
bmd_accepts_the_exact_empty_library_header :: proc(t: ^testing.T) {
	data: [32]u8
	data[0] = 25
	library, error := parse_bmd(data[:])
	defer destroy_bmd(&library)
	testing.expect_value(t, error, Graphics_Error.None)
	testing.expect_value(t, library.version, u32(25))
	testing.expect_value(t, len(library.sprites), 0)
}

@(test)
fnt_decodes_metrics_sparse_pixels_row_origins_and_empty_rows :: proc(t: ^testing.T) {
	records := []Bitmap_Record{
		{},
		{encoding = 1, hotspot_y = -2, width = 4, height = 2},
	}
	data := make_fnt_fixture(records, []u8{1, 'a', 0x81, 1, 'b', 0}, []u32{1 << 22, 0xffffffff}, line_height = 4)
	defer delete(data)
	font, error := parse_fnt(data[:])
	defer destroy_fnt(&font)
	testing.expect_value(t, error, Graphics_Error.None)
	testing.expect_value(t, font.line_height, 4)
	testing.expect_value(t, font.glyph_count, 1)
	testing.expect_value(t, len(font.glyphs), 2)
	if len(font.glyphs) == 2 {
		testing.expect_value(t, len(font.glyphs[0].pixels), 0)
		expect_bytes(t, font.glyphs[1].pixels, []u8{0, 'a', 0, 'b', 0, 0, 0, 0})
		_, ok := font_glyph(&font, 2)
		testing.expect(t, !ok)
	}
}

@(test)
fnt_supports_shared_rows_and_encoded_suffixes :: proc(t: ^testing.T) {
	shared_records := []Bitmap_Record{
		{encoding = 1, width = 1, height = 1, row_offset = 0},
		{encoding = 1, width = 1, height = 1, row_offset = 0},
	}
	shared_data := make_fnt_fixture(shared_records, []u8{1, 'z', 0}, []u32{0})
	font, error := parse_fnt(shared_data[:])
	testing.expect_value(t, error, Graphics_Error.None)
	testing.expect_value(t, font.row_count, u32(1))
	testing.expect_value(t, font.logical_row_count, u32(2))
	if len(font.glyphs) == 2 {
		expect_bytes(t, font.glyphs[0].pixels, font.glyphs[1].pixels)
	}
	destroy_fnt(&font)
	delete(shared_data)

	suffix_records := []Bitmap_Record{
		{encoding = 1, width = 2, height = 2, row_offset = 0},
		{encoding = 1, width = 1, height = 1, row_offset = 2},
	}
	suffix_data := make_fnt_fixture(
		suffix_records,
		[]u8{2, 5, 5, 0, 2, 1, 1, 0, 0xaa, 0xbb, 0},
		[]u32{0, 4, 5},
	)
	font, error = parse_fnt(suffix_data[:])
	defer destroy_fnt(&font)
	defer delete(suffix_data)
	testing.expect_value(t, error, Graphics_Error.None)
	if len(font.glyphs) == 2 {
		expect_bytes(t, font.glyphs[0].pixels, []u8{5, 5, 1, 1})
		expect_bytes(t, font.glyphs[1].pixels, []u8{1})
	}
}

@(test)
fnt_rejects_gaps_and_wrong_logical_row_counts :: proc(t: ^testing.T) {
	gap := make_fnt_fixture([]Bitmap_Record{{encoding = 1, width = 1, height = 1, row_offset = 1}}, []u8{0}, []u32{0})
	_, error := parse_fnt(gap[:])
	testing.expect_value(t, error, Graphics_Error.Invalid_Rows)
	delete(gap)

	wrong_count := make_fnt_fixture([]Bitmap_Record{{encoding = 1, width = 1, height = 1}}, []u8{0}, []u32{0})
	wrong_count[28] = 2
	_, error = parse_fnt(wrong_count[:])
	testing.expect_value(t, error, Graphics_Error.Invalid_Rows)
	delete(wrong_count)
}

@(test)
bmd_bobs_start_at_the_libraries_first_bob :: proc(t: ^testing.T) {
	// Base_Charakter_2_packed numbers its records from bob 2800.
	library := Bmd_File{first_bob = 2800}
	library.sprites = make([dynamic]Sprite, context.temp_allocator)
	defer delete(library.sprites)
	append(&library.sprites,
		Sprite{encoding = 1, width = 2, height = 3},
		Sprite{},
		Sprite{encoding = 1, width = 4, height = 5},
	)
	_, ok := bmd_bob(&library, 2799)
	testing.expect(t, !ok)
	sprite, found := bmd_bob(&library, 2800)
	testing.expect(t, found && sprite == &library.sprites[0])
	// An encoding-0 placeholder is no sprite, though it is in range.
	_, ok = bmd_bob(&library, 2801)
	testing.expect(t, !ok)
	testing.expect(t, bmd_bob_in_range(&library, 2801))
	sprite, found = bmd_bob(&library, 2802)
	testing.expect(t, found && sprite == &library.sprites[2])
	_, ok = bmd_bob(&library, 2803)
	testing.expect(t, !ok)
	testing.expect(t, !bmd_bob_in_range(&library, 2803))
	testing.expect(t, !bmd_bob_in_range(&library, 2))

	animation := Animation{bob_offset = 2800}
	animation.bobs = make([dynamic]int, context.temp_allocator)
	defer delete(animation.bobs)
	append(&animation.bobs, 0, 2)
	testing.expect(t, animation_bobs_in_library(&animation, &library))
	append(&animation.bobs, 3)
	testing.expect(t, !animation_bobs_in_library(&animation, &library))
	animation.bob_offset = 0
	clear(&animation.bobs)
	append(&animation.bobs, 4)
	testing.expect(t, !animation_bobs_in_library(&animation, &library))
}
