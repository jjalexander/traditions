package cultures

import "core:encoding/endian"
import "core:fmt"
import "core:os"
import "core:strings"

// Everything the engine derives from the player's installation is extracted once into
// a subdirectory of that installation (<game>/traditions-cache) and reused on later
// runs. It is derived data: never committed, safe to delete, regenerated from the
// player's own files.
GAME_CACHE_DIR :: "traditions-cache"
CACHE_LIBRARY_MAGIC :: "TRDBMD01"
CACHE_LIBRARY_VERSION :: u32(1)

cache_root_for :: proc(installation: ^Installation, allocator := context.allocator) -> string {
	return fmt.aprintf("%s/%s", installation.root, GAME_CACHE_DIR, allocator = allocator)
}

// cache_source_hash identifies a source file by content, so an updated installation
// invalidates its cache entry instead of loading stale pixels.
cache_source_hash :: proc(bytes: []u8) -> u64 {
	hash := u64(0xcbf29ce484222325)
	for value in bytes {
		hash = (hash ~ u64(value)) * 0x100000001b3
	}
	return hash
}

cache_library_path :: proc(root, library_name: string, source: []u8, allocator := context.allocator) -> string {
	safe := make([dynamic]u8, 0, len(library_name), context.temp_allocator)
	for index in 0 ..< len(library_name) {
		value := library_name[index]
		if value == u8(47) || value == u8(92) || value == u8(58) { value = u8(95) }
		append(&safe, value)
	}
	return fmt.aprintf("%s/%s-%016x.bin", root, string(safe[:]), cache_source_hash(source), allocator = allocator)
}

cache_append_u32 :: proc(buffer: ^[dynamic]u8, value: u32) {
	bytes: [4]u8
	endian.put_u32(bytes[:], .Little, value)
	append(buffer, ..bytes[:])
}

cache_append_i32 :: proc(buffer: ^[dynamic]u8, value: i32) {
	cache_append_u32(buffer, u32(value))
}

cache_append_u64 :: proc(buffer: ^[dynamic]u8, value: u64) {
	bytes: [8]u8
	endian.put_u64(bytes[:], .Little, value)
	append(buffer, ..bytes[:])
}

// cache_write_library stores a parsed BMD so later runs skip the decode.
cache_write_library :: proc(root, library_name: string, source: []u8, library: ^Bmd_File) -> bool {
	if root == "" { return false }
	// The directory may already exist; the write below reports a real failure.
	_ = os.make_directory_all(root)
	buffer := make([dynamic]u8, 0, 64 + len(library.row_entries) * 4 + len(library.sprites) * 64)
	defer delete(buffer)
	for character in CACHE_LIBRARY_MAGIC { append(&buffer, u8(character)) }
	cache_append_u32(&buffer, CACHE_LIBRARY_VERSION)
	cache_append_u64(&buffer, u64(len(source)))
	cache_append_u64(&buffer, cache_source_hash(source))
	cache_append_u32(&buffer, library.version)
	cache_append_u32(&buffer, library.compressed_size)
	cache_append_u32(&buffer, library.row_count)
	cache_append_u32(&buffer, library.unknown_4)
	cache_append_u32(&buffer, library.unknown_24)
	cache_append_u32(&buffer, library.unknown_28)
	cache_append_u32(&buffer, u32(len(library.sprites)))
	for entry in library.row_entries { cache_append_u32(&buffer, entry) }
	for sprite in library.sprites {
		cache_append_u32(&buffer, sprite.encoding)
		cache_append_i32(&buffer, i32(sprite.hotspot_x))
		cache_append_i32(&buffer, i32(sprite.hotspot_y))
		cache_append_u32(&buffer, u32(sprite.width))
		cache_append_u32(&buffer, u32(sprite.height))
		cache_append_u32(&buffer, sprite.row_offset)
		cache_append_u32(&buffer, sprite.reserved)
		flags: u8 = 0
		if len(sprite.pixels) > 0 { flags |= 1 }
		if len(sprite.coverage) > 0 { flags |= 2 }
		append(&buffer, flags)
		if flags & 1 != 0 { append(&buffer, ..sprite.pixels) }
		if flags & 2 != 0 { append(&buffer, ..sprite.coverage) }
	}
	path := cache_library_path(root, library_name, source)
	write_error := os.write_entire_file(path, buffer[:])
	return write_error == nil
}

// cache_has_library answers whether an extracted copy exists for these source bytes.
cache_has_library :: proc(root, library_name: string, source: []u8) -> bool {
	if root == "" { return false }
	path := cache_library_path(root, library_name, source, context.temp_allocator)
	info, error := os.stat(path, context.temp_allocator)
	return error == nil && info.size > 0
}

cache_read_library :: proc(root, library_name: string, source: []u8, allocator := context.allocator) -> (library: Bmd_File, ok: bool) {
	if root == "" { return {}, false }
	path := cache_library_path(root, library_name, source, context.temp_allocator)
	bytes, read_error := os.read_entire_file(path, context.temp_allocator)
	if read_error != nil { return {}, false }
	if len(bytes) < 8 + 4 + 8 + 8 + 6 * 4 + 4 { return {}, false }
	if string(bytes[:8]) != CACHE_LIBRARY_MAGIC { return {}, false }
	at := 8
	take_u32 :: proc(bytes: []u8, at: ^int) -> u32 {
		value, _ := endian.get_u32(bytes[at^:at^ + 4], .Little)
		at^ += 4
		return value
	}
	take_u64 :: proc(bytes: []u8, at: ^int) -> u64 {
		value, _ := endian.get_u64(bytes[at^:at^ + 8], .Little)
		at^ += 8
		return value
	}
	version := take_u32(bytes, &at)
	if version != CACHE_LIBRARY_VERSION { return {}, false }
	source_size := take_u64(bytes, &at)
	source_hash := take_u64(bytes, &at)
	if source_size != u64(len(source)) || source_hash != cache_source_hash(source) { return {}, false }
	library.version = take_u32(bytes, &at)
	library.compressed_size = take_u32(bytes, &at)
	library.row_count = take_u32(bytes, &at)
	library.unknown_4 = take_u32(bytes, &at)
	library.unknown_24 = take_u32(bytes, &at)
	library.unknown_28 = take_u32(bytes, &at)
	sprite_count := take_u32(bytes, &at)
	library.row_entries = make([]u32, int(library.row_count), allocator)
	for index in 0 ..< int(library.row_count) {
		if at + 4 > len(bytes) { return {}, false }
		library.row_entries[index] = take_u32(bytes, &at)
	}
	library.sprites = make([dynamic]Sprite, 0, int(sprite_count), allocator)
	for _ in 0 ..< int(sprite_count) {
		if at + 29 > len(bytes) { return {}, false }
		sprite := Sprite{
			encoding = take_u32(bytes, &at),
			hotspot_x = i32(take_u32(bytes, &at)),
			hotspot_y = i32(take_u32(bytes, &at)),
			width = int(take_u32(bytes, &at)),
			height = int(take_u32(bytes, &at)),
			row_offset = take_u32(bytes, &at),
			reserved = take_u32(bytes, &at),
		}
		flags := bytes[at]
		at += 1
		pixels_size := sprite.width * sprite.height
		if flags & 1 != 0 {
			if at + pixels_size > len(bytes) { return {}, false }
			sprite.pixels = make([]u8, pixels_size, allocator)
			copy(sprite.pixels, bytes[at:at + pixels_size])
			at += pixels_size
		}
		if flags & 2 != 0 {
			if at + pixels_size > len(bytes) { return {}, false }
			sprite.coverage = make([]u8, pixels_size, allocator)
			copy(sprite.coverage, bytes[at:at + pixels_size])
			at += pixels_size
		}
		append(&library.sprites, sprite)
	}
	if at != len(bytes) {
		destroy_bmd(&library)
		return {}, false
	}
	return library, true
}
