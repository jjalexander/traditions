// sprite_sheet writes selected BMD sprites as PPM, either with the library's
// own palette or a named palette PCX from the GUI palettes folder.
package main

import "core:fmt"
import "core:os"
import "core:strconv"
import p "../probe"
import traditions "traditions:cultures"

main :: proc() {
	args := p.parse_args("sprite_sheet.odin", "--library PATH --palette PATH --archive data.lib|data_m.lib|data_v.lib first-last")
	library_path, palette_path, archive_name := "", "", "data.lib"
	first, last := 0, 0
	index := 0
	for index < len(args.rest) {
		switch args.rest[index] {
		case "--library":
			index += 1
			if index >= len(args.rest) { os.exit(2) }
			library_path = args.rest[index]
		case "--palette":
			index += 1
			if index >= len(args.rest) { os.exit(2) }
			palette_path = args.rest[index]
		case "--archive":
			index += 1
			if index >= len(args.rest) { os.exit(2) }
			archive_name = args.rest[index]
		case:
			range_text := args.rest[index]
			dash := -1
			for c, i in range_text { if c == '-' { dash = i; break } }
			if dash < 0 { os.exit(2) }
			if value, ok := strconv.parse_int(range_text[:dash]); ok { first = value }
			if value, ok := strconv.parse_int(range_text[dash + 1:]); ok { last = value }
		}
		index += 1
	}
	if library_path == "" || last < first { fmt.eprintln("need --library and first-last"); os.exit(2) }
	archive, ok := p.open_archive(args.game, archive_name)
	if !ok { os.exit(1) }
	defer traditions.destroy_archive(&archive)
	if !p.ensure_directory(args.out) { os.exit(1) }

	palette := [256]traditions.Rgb{}
	if palette_path != "" {
		bytes, found := traditions.archive_read(&archive, palette_path)
		if !found { fmt.eprintln("missing palette", palette_path); os.exit(1) }
		image, error := traditions.parse_pcx(bytes, context.temp_allocator)
		if error != .None { fmt.eprintln("palette:", error); os.exit(1) }
		palette = image.palette
		traditions.destroy_pcx(&image, context.temp_allocator)
	}
	bytes, found := traditions.archive_read(&archive, library_path)
	if !found { fmt.eprintln("missing library", library_path); os.exit(1) }
	library, error := traditions.parse_bmd(bytes)
	if error != .None { fmt.eprintln("bmd:", error); os.exit(1) }
	defer traditions.destroy_bmd(&library)
	if len(palette_path) == 0 { palette = [256]traditions.Rgb{} }
	for sprite_index in first ..= min(last, len(library.sprites) - 1) {
		sprite := library.sprites[sprite_index]
		if palette_path == "" {
			for value in sprite.pixels { palette[value] = traditions.Rgb{u8(value), u8(value), u8(value)} }
		}
		out := fmt.tprintf("%s/sprite-%03d.ppm", args.out, sprite_index)
		_ = p.write_ppm(out, sprite.width, sprite.height, sprite.pixels, palette)
		fmt.printfln("sprite %d %dx%d hotspot %d,%d", sprite_index, sprite.width, sprite.height, sprite.hotspot_x, sprite.hotspot_y)
	}
}
