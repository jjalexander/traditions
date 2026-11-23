// palette_dump prints a PCX's 256-entry palette and optionally writes its raster
// as PPM. Paths are archive-relative, e.g. data/system/palette.pcx.
package main

import "core:fmt"
import "core:os"
import "core:strconv"
import p "../probe"
import traditions "traditions:cultures"

main :: proc() {
	args := p.parse_args("palette_dump.odin", "[--archive data.lib|data_m.lib|data_v.lib] path.pcx ...")
	archive_name := "data.lib"
	paths := make([dynamic]string, context.temp_allocator)
	index := 0
	for index < len(args.rest) {
		if args.rest[index] == "--archive" {
			index += 1
			if index >= len(args.rest) { os.exit(2) }
			archive_name = args.rest[index]
		} else {
			append(&paths, args.rest[index])
		}
		index += 1
	}
	if len(paths) == 0 { fmt.eprintln("give at least one PCX path"); os.exit(2) }
	archive, ok := p.open_archive(args.game, archive_name)
	if !ok { os.exit(1) }
	defer traditions.destroy_archive(&archive)
	if !p.ensure_directory(args.out) { os.exit(1) }
	for path in paths {
		bytes, found := traditions.archive_read(&archive, path)
		if !found { fmt.println("missing", path); continue }
		image, error := traditions.parse_pcx(bytes, context.temp_allocator)
		if error != .None { fmt.println("error", path, error); continue }
		fmt.println("FILE", path, "size", image.width, image.height, "pixels", len(image.pixels))
		for row in 0 ..< 16 {
			fmt.printf("%03d:", row * 16)
			for column in 0 ..< 16 {
				colour := image.palette[row * 16 + column]
				fmt.printf(" %02x%02x%02x", colour.r, colour.g, colour.b)
			}
			fmt.println()
		}
		name := p.basename(path)
		out := fmt.tprintf("%s/raster-%s.ppm", args.out, name)
		_ = p.write_ppm(out, image.width, image.height, image.pixels, image.palette)
		traditions.destroy_pcx(&image, context.temp_allocator)
	}
	_ = strconv.parse_int
}
