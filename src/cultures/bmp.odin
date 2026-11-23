package cultures

// The original GUI uses uncompressed bottom-up Windows BMP images: a 24-bit
// background and 8-bit palette files. Decode pixels into top-down RGB storage
// while retaining the indexed source and original palette for palette styles.
Bmp_Image :: struct {
	width, height:       int,
	bits_per_pixel:     u16,
	declared_file_size: u32,
	pixel_offset:       u32,
	dib_header_size:    u32,
	pixels_per_meter_x: i32,
	pixels_per_meter_y: i32,
	colors_used:        u32,
	important_colors:   u32,
	palette:            [256]Rgb,
	indices:            []u8,
	pixels:             []Rgb,
	// Opaque bytes following the fully accounted pixel array. Some original
	// indexed pictures include them; preserve rather than discard or interpret.
	trailing:           []u8,
}

destroy_bmp :: proc(image: ^Bmp_Image, allocator := context.allocator) {
	delete(image.indices, allocator)
	delete(image.pixels, allocator)
	delete(image.trailing, allocator)
	image^ = Bmp_Image{}
}

parse_bmp :: proc(data: []u8, allocator := context.allocator) -> (Bmp_Image, Graphics_Error) {
	image: Bmp_Image
	success := false
	defer if !success { destroy_bmp(&image, allocator) }
	if len(data) < 54 { return Bmp_Image{}, .Too_Short }
	if data[0] != 'B' || data[1] != 'M' { return Bmp_Image{}, .Unsupported_Header }
	image.declared_file_size = read_u32(data, 2)
	if read_u16(data, 6) != 0 || read_u16(data, 8) != 0 { return Bmp_Image{}, .Invalid_Flags }
	image.pixel_offset = read_u32(data, 10)
	image.dib_header_size = read_u32(data, 14)
	if image.dib_header_size != 40 || int(image.declared_file_size) != len(data) {
		return Bmp_Image{}, .Unsupported_Header
	}
	width := i32(read_u32(data, 18))
	height := i32(read_u32(data, 22))
	planes := read_u16(data, 26)
	image.bits_per_pixel = read_u16(data, 28)
	compression := read_u32(data, 30)
	declared_pixels := read_u32(data, 34)
	image.pixels_per_meter_x = i32(read_u32(data, 38))
	image.pixels_per_meter_y = i32(read_u32(data, 42))
	image.colors_used = read_u32(data, 46)
	image.important_colors = read_u32(data, 50)
	// A negative height is the distinct top-down BMP variant, not present in
	// the established original GUI resources. Do not silently reinterpret it.
	if width <= 0 || height <= 0 || planes != 1 { return Bmp_Image{}, .Unsupported_Header }
	if (image.bits_per_pixel != 8 && image.bits_per_pixel != 24) || compression != 0 {
		return Bmp_Image{}, .Unsupported_Header
	}
	image.width, image.height = int(width), int(height)
	bytes_per_pixel := int(image.bits_per_pixel) / 8
	stride64 := (u64(image.width) * u64(bytes_per_pixel) + 3) & ~u64(3)
	pixel_bytes := stride64 * u64(image.height)
	// BI_RGB permits biSizeImage to be zero. A nonzero declaration must still
	// account exactly for every padded source row.
	if pixel_bytes > u64(len(data)) || (declared_pixels != 0 && u64(declared_pixels) != pixel_bytes) {
		return Bmp_Image{}, .Invalid_Stride
	}
	palette_entries := 0
	if image.bits_per_pixel == 8 {
		palette_entries = int(image.colors_used)
		if palette_entries == 0 { palette_entries = 256 }
		if palette_entries < 1 || palette_entries > 256 { return Bmp_Image{}, .Invalid_Flags }
		for i in 0 ..< palette_entries {
			at := 54 + i * 4
			if at + 4 > len(data) { return Bmp_Image{}, .Truncated_Run }
			// DIB palette entries are B, G, R, reserved.
			if data[at + 3] != 0 { return Bmp_Image{}, .Invalid_Flags }
			image.palette[i] = Rgb{data[at + 2], data[at + 1], data[at]}
		}
	}
	expected_offset := 54 + palette_entries * 4
	if int(image.pixel_offset) != expected_offset { return Bmp_Image{}, .Invalid_Block }
	pixel_end := u64(image.pixel_offset) + pixel_bytes
	if pixel_end > u64(len(data)) { return Bmp_Image{}, .Truncated_Run }
	if pixel_end < u64(len(data)) {
		image.trailing = make([]u8, len(data) - int(pixel_end), allocator)
		copy(image.trailing, data[int(pixel_end):])
	}
	stride := int(stride64)
	count64 := u64(image.width) * u64(image.height)
	if count64 > u64(len(data)) { return Bmp_Image{}, .Invalid_Dimensions }
	count := int(count64)
	image.pixels = make([]Rgb, count, allocator)
	if image.bits_per_pixel == 8 { image.indices = make([]u8, count, allocator) }
	for y in 0 ..< image.height {
		source_y := image.height - 1 - y
		row := int(image.pixel_offset) + source_y * stride
		for x in 0 ..< image.width {
			at := row + x * bytes_per_pixel
			index := y * image.width + x
			if image.bits_per_pixel == 24 {
				image.pixels[index] = Rgb{data[at + 2], data[at + 1], data[at]}
			} else {
				value := data[at]
				if int(value) >= palette_entries { return Bmp_Image{}, .Invalid_Row_Entry }
				image.indices[index] = value
				image.pixels[index] = image.palette[value]
			}
		}
		// Row padding has no pixels semantics but must be consumed exactly.
		_ = stride - image.width * bytes_per_pixel
	}
	success = true
	return image, .None
}
