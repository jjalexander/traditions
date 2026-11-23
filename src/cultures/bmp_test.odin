package cultures

import "core:testing"

write_u16_fixture :: proc(data: []u8, at: int, value: u16) {
	data[at], data[at + 1] = u8(value), u8(value >> 8)
}

write_u32_fixture :: proc(data: []u8, at: int, value: u32) {
	data[at], data[at + 1], data[at + 2], data[at + 3] = u8(value), u8(value >> 8), u8(value >> 16), u8(value >> 24)
}

make_bmp_fixture :: proc(width, height: int, bits: u16, pixels: []u8, palette: []Rgb = nil, palette_count := 256) -> [dynamic]u8 {
	bytes_per_pixel := int(bits) / 8
	stride := ((width * bytes_per_pixel + 3) / 4) * 4
	palette_bytes := palette_count * 4 if bits == 8 else 0
	size := 54 + palette_bytes + stride * height
	data := make([]u8, size, context.temp_allocator)
	defer delete(data, context.temp_allocator)
	data[0], data[1] = 'B', 'M'
	write_u32_fixture(data, 2, u32(size))
	write_u32_fixture(data, 10, u32(54 + palette_bytes))
	write_u32_fixture(data, 14, 40)
	write_u32_fixture(data, 18, u32(width))
	write_u32_fixture(data, 22, u32(height))
	write_u16_fixture(data, 26, 1)
	write_u16_fixture(data, 28, bits)
	write_u32_fixture(data, 34, u32(stride * height))
	if bits == 8 { write_u32_fixture(data, 46, u32(palette_count)) }
	for color, i in palette {
		at := 54 + i * 4
		data[at], data[at + 1], data[at + 2] = color.b, color.g, color.r
	}
	// Fixtures are supplied in file order (bottom row first), including padding.
	for value, i in pixels {
		if i < stride * height { data[54 + palette_bytes + i] = value }
	}
	result: [dynamic]u8
	append(&result, ..data)
	return result
}

@(test)
test_bmp_24_decodes_bottom_up_rows_and_padding :: proc(t: ^testing.T) {
	// Two 3-byte pixels require two padding bytes. Top-down RGB result must
	// reverse the bottom-up BGR file rows.
	pixels := []u8{
		3, 2, 1, 6, 5, 4, 99, 88,
		9, 8, 7, 12, 11, 10, 77, 66,
	}
	data := make_bmp_fixture(2, 2, 24, pixels)
	defer delete(data)
	image, error := parse_bmp(data[:])
	defer destroy_bmp(&image)
	testing.expect(t, error == .None)
	testing.expect(t, image.width == 2 && image.height == 2 && image.bits_per_pixel == 24)
	testing.expect(t, image.pixels[0] == Rgb{7, 8, 9})
	testing.expect(t, image.pixels[1] == Rgb{10, 11, 12})
	testing.expect(t, image.pixels[2] == Rgb{1, 2, 3})
	testing.expect(t, image.pixels[3] == Rgb{4, 5, 6})
}

@(test)
test_bmp_8_preserves_indices_palette_and_row_order :: proc(t: ^testing.T) {
	palette := make([]Rgb, 256, context.temp_allocator)
	defer delete(palette, context.temp_allocator)
	palette[0], palette[1], palette[2] = Rgb{0, 0, 0}, Rgb{10, 20, 30}, Rgb{40, 50, 60}
	data := make_bmp_fixture(2, 1, 8, []u8{1, 2, 0, 0}, palette)
	defer delete(data)
	image, error := parse_bmp(data[:])
	defer destroy_bmp(&image)
	testing.expect(t, error == .None)
	testing.expect(t, image.indices[0] == 1 && image.indices[1] == 2)
	testing.expect(t, image.pixels[0] == palette[1] && image.pixels[1] == palette[2])
}

@(test)
test_bmp_uncompressed_allows_zero_declared_image_size :: proc(t: ^testing.T) {
	data := make_bmp_fixture(2, 1, 8, []u8{0, 1, 0, 0}, palette_count = 2)
	defer delete(data)
	write_u32_fixture(data[:], 34, 0)
	image, error := parse_bmp(data[:])
	defer destroy_bmp(&image)
	testing.expect(t, error == .None)
	testing.expect(t, len(image.indices) == 2 && image.indices[1] == 1)
	write_u32_fixture(data[:], 34, 3)
	invalid, invalid_error := parse_bmp(data[:])
	defer destroy_bmp(&invalid)
	testing.expect_value(t, invalid_error, Graphics_Error.Invalid_Stride)
}

@(test)
test_bmp_preserves_trailing_and_rejects_variants_truncation_and_indices :: proc(t: ^testing.T) {
	data := make_bmp_fixture(1, 1, 24, []u8{3, 2, 1, 0})
	defer delete(data)
	cases: []struct{name: string, at: int, value: u8} = {
		{"signature", 0, 0}, {"planes", 26, 2}, {"depth", 28, 32}, {"compression", 30, 1}, {"top-down", 22, 0xff},
	}
	for item in cases {
		cloned := make([]u8, len(data))
		copy(cloned, data[:])
		cloned[item.at] = item.value
		if item.name == "top-down" { cloned[22], cloned[23], cloned[24], cloned[25] = 0xff, 0xff, 0xff, 0xff }
		image, error := parse_bmp(cloned)
		testing.expect(t, error == .Unsupported_Header, item.name)
		destroy_bmp(&image)
		delete(cloned)
	}
	short := data[:len(data) - 1]
	image, error := parse_bmp(short)
	testing.expect(t, error != .None)
	destroy_bmp(&image)
	extra: [dynamic]u8
	append(&extra, ..data[:])
	append(&extra, 0x7f)
	write_u32_fixture(extra[:], 2, u32(len(extra)))
	image, error = parse_bmp(extra[:])
	testing.expect(t, error == .None)
	testing.expect(t, len(image.trailing) == 1 && image.trailing[0] == 0x7f)
	destroy_bmp(&image)
	delete(extra)
	indexed := make_bmp_fixture(1, 1, 8, []u8{3, 0, 0, 0}, palette_count = 2)
	defer delete(indexed)
	image, error = parse_bmp(indexed[:])
	testing.expect(t, error == .Invalid_Row_Entry)
	destroy_bmp(&image)
}
