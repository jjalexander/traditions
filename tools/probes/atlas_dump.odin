// atlas_dump writes terrain/transition atlas PCX files as PPM with palette
// index zero shown as magenta, so atlas margins are visible.
package main

import "core:fmt"
import "core:os"
import p "../probe"
import traditions "traditions:cultures"

main :: proc() {
	args := p.parse_args("atlas_dump.odin", "[set-id ...]")
	if !p.ensure_directory(args.out) { os.exit(1) }
	visuals, ok := p.open_archive(args.game, "data_v.lib")
	if !ok { os.exit(1) }
	defer traditions.destroy_archive(&visuals)
	sets := make([dynamic]int)
	defer delete(sets)
	if len(args.rest) == 0 {
		append(&sets, 1, 2, 3, 6, 10, 11, 21)
	} else {
		for text in args.rest {
			value := 0
			for c in text {
				if c < '0' || c > '9' { value = -1; break }
				value = value * 10 + int(c - '0')
			}
			if value < 0 { fmt.eprintln("invalid set id", text); os.exit(2) }
			append(&sets, value)
		}
	}
	for set in sets {
		path := fmt.tprintf("data_v/ve_graphics/textures1/free/text_%03d.pcx", set)
		bytes, found := traditions.archive_read(&visuals, path)
		if !found { fmt.println("missing", path); continue }
		image, error := traditions.parse_pcx(bytes, context.temp_allocator)
		if error != .None { fmt.println("error", path, error); continue }
		out := fmt.tprintf("%s/atlas-%03d.ppm", args.out, set)
		_ = p.write_ppm(out, image.width, image.height, image.pixels, image.palette)
		traditions.destroy_pcx(&image, context.temp_allocator)
	}
}
