package probe

import "core:fmt"
import "core:os"
import "core:strings"
import traditions "traditions:cultures"

// Support code shared by the installed-data probes under tools/probes.
//
// Every probe takes --game <installation> so the tools stay portable: they never
// carry a hard-coded installation path and never bundle original data. Output
// goes to stdout, or to PPM files under --out (default test-tmp).

usage :: proc(name, extra: string) {
	fmt.eprintfln("Usage: odin run tools/probes/%s.odin -file -collection:traditions=src -collection:probe=tools/probe -- --game PATH %s", name, extra)
	os.exit(2)
}

Args :: struct {
	game: string,
	out:  string,
	rest: []string,
}

parse_args :: proc(name, extra: string) -> Args {
	args := Args{out = "test-tmp"}
	raw := os.args[1:]
	index := 0
	for index < len(raw) {
		switch raw[index] {
		case "--game":
			index += 1
			if index >= len(raw) { usage(name, extra) }
			args.game = raw[index]
		case "--out":
			index += 1
			if index >= len(raw) { usage(name, extra) }
			args.out = raw[index]
		case:
			args.rest = raw[index:]
			return args
		}
		index += 1
	}
	if args.game == "" { usage(name, extra) }
	return args
}

open_archive :: proc(installation: string, archive: string) -> (traditions.Archive, bool) {
	path := fmt.tprintf("%s/data_l/%s", installation, archive)
	loaded, error := traditions.load_archive(path)
	if error != .None {
		fmt.eprintfln("could not open %s: %v", path, error)
		return traditions.Archive{}, false
	}
	return loaded, true
}

// stem returns the file name without directory or .bmd extension, matching how
// landscape/creature declarations reference libraries ("trees_packed").
stem :: proc(path: string) -> string {
	start := 0
	for c, i in path {
		if c == '/' || c == '\\' { start = i + 1 }
	}
	base := path[start:]
	if len(base) > 4 {
		suffix := base[len(base) - 4:]
		if suffix == ".bmd" || suffix == ".BMD" { return base[:len(base) - 4] }
	}
	return base
}

basename :: proc(path: string) -> string {
	start := 0
	for c, i in path {
		if c == '/' || c == '\\' { start = i + 1 }
	}
	return path[start:]
}

// Library_Cache resolves declaration library names to parsed BMD files and keeps
// them alive for the probe's lifetime.
Library_Cache :: struct {
	archive: ^traditions.Archive,
	entries: [dynamic]traditions.Named_Bmd,
}

destroy :: proc(cache: ^Library_Cache) {
	for &entry in cache.entries { traditions.destroy_bmd(&entry.library) }
	delete(cache.entries)
	cache^ = Library_Cache{}
}

find :: proc(cache: ^Library_Cache, reference: string) -> (^traditions.Bmd_File, bool) {
	wanted := stem(reference)
	for &entry in cache.entries {
		if traditions.entry_name_equal(stem(entry.name), wanted) { return &entry.library, true }
	}
	for entry in cache.archive.entries {
		if !traditions.entry_name_equal(stem(entry.name), wanted) { continue }
		bytes, found := traditions.archive_read(cache.archive, entry.name)
		if !found { continue }
		library, error := traditions.parse_bmd(bytes)
		if error != .None { return nil, false }
		append(&cache.entries, traditions.Named_Bmd{name = entry.name, library = library})
		return &cache.entries[len(cache.entries) - 1].library, true
	}
	return nil, false
}

// write_ppm writes a binary PPM. `sample` maps a source byte to an RGB triple.
write_ppm :: proc(path: string, width, height: int, source: []u8, palette: [256]traditions.Rgb, zero_magenta := true) -> bool {
	header := fmt.tprintf("P6\n%d %d\n255\n", width, height)
	data := make([dynamic]u8)
	defer delete(data)
	for c in header { append(&data, u8(c)) }
	for value in source {
		colour := palette[value]
		if zero_magenta && value == 0 { colour = traditions.Rgb{255, 0, 255} }
		append(&data, colour.r, colour.g, colour.b)
	}
	if error := os.write_entire_file(path, data[:]); error != os.ERROR_NONE {
		fmt.eprintfln("could not write %s", path)
		return false
	}
	fmt.println("wrote", path)
	return true
}

ensure_directory :: proc(path: string) -> bool {
	if error := os.make_directory_all(path); error != os.ERROR_NONE {
		// A directory that already exists reports an error on some platforms;
		// verify instead of guessing an error code.
		if info, stat_error := os.stat(path, context.temp_allocator); stat_error == os.ERROR_NONE && info.type == .Directory {
			return true
		}
		fmt.eprintfln("could not create %s", path)
		return false
	}
	return true
}

lower_contains :: proc(text, needle: string) -> bool {
	return strings.contains(strings.to_lower(text, context.temp_allocator), needle)
}
