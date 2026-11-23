package cultures

import "core:fmt"

// Map families follow the installed filename prefixes: campaign chapters `c<N>_`,
// free maps `f_`, multiplayer `m_`, scenarios `s_`, islands `i_`. The check only
// reports the split; it does not infer campaign progression from it.
corpus_count_map_family :: proc(stats: ^Corpus_Stats, name: string) {
	base := name
	for i in 0 ..< len(base) {
		if base[i] == '/' || base[i] == '\\' { base = base[i + 1:] }
	}
	if len(base) < 2 { return }
	switch base[0] {
	case 'c', 'C': stats.map_campaigns += 1
	case 'f', 'F': stats.map_free += 1
	case 'm', 'M': stats.map_multiplayer += 1
	case 's', 'S': stats.map_scenarios += 1
	case 'i', 'I': stats.map_islands += 1
	}
}

Corpus_Stats :: struct {
	archive_entries:       int,
	other_entries:         int,
	cif_files:             int,
	cif_lines:             int,
	pcx_files:             int,
	pcx_pixels:            int,
	bmp_files:             int,
	bmp_pixels:            int,
	bmd_files:             int,
	bmd_sprites:           int,
	bmd_rows:              int,
	fnt_files:             int,
	fnt_glyphs:            int,
	fnt_rows:              int,
	cdf_remap_files:       int,
	remap_tables:          int,
	remap16_tables:        int,
	terrain_patterns:      int,
	terrain_transitions:   int,
	terrain_definitions:   int,
	terrain_unresolved:    int,
	terrain_atlases:       int,
	map_files:             int,
	map_layers:            int,
	map_placements:        int,
	mission_files:         int,
	mission_houses:        int,
	mission_houses_unresolved: int,
	mission_creatures:     int,
	mission_creatures_drawn: int,
	mission_creatures_offset: int,
	mission_creatures_unmapped: int,
	mission_creatures_unresolved: int,
	mission_unmodelled_commands: int,
	map_landscape_names:   int,
	map_landscape_unresolved: int,
	map_frame_overflows:   int,
	map_campaigns:         int,
	map_free:              int,
	map_multiplayer:       int,
	map_scenarios:         int,
	map_islands:           int,
	unsupported_files:     int,
	corrupt_files:         int,
	animations:            int,
	animation_frames:      int,
	resolved_animations:   int,
	unresolved_animations: int,
	gui_screens:           int,
	gui_controls:          int,
	gui_layouts:           int,
	gui_sprite_parts:      int,
	gui_palette_refs:      int,
	language_tables:       int,
	language_strings:      int,
}

extension_is :: proc(name, extension: string) -> bool {
	if len(name) < len(extension) {
		return false
	}
	suffix := name[len(name) - len(extension):]
	for i in 0 ..< len(extension) {
		c := suffix[i]
		if c >= 'A' && c <= 'Z' {
			c += 'a' - 'A'
		}
		if c != extension[i] {
			return false
		}
	}
	return true
}

corpus_unsupported :: proc(stats: ^Corpus_Stats, name, reason: string) {
	stats.unsupported_files += 1
	fmt.printfln("UNSUPPORTED %s: %s", name, reason)
}

corpus_corrupt :: proc(stats: ^Corpus_Stats, name: string, error: $E) {
	stats.corrupt_files += 1
	fmt.eprintfln("CORRUPT %s: %v", name, error)
}

check_corpus :: proc(installation: ^Installation) -> (Corpus_Stats, bool) {
	stats: Corpus_Stats
	for path in installation.archive_paths {
		archive, archive_error := load_archive(path)
		if archive_error != .None {
			fmt.eprintfln("CORRUPT archive %s: %v", path, archive_error)
			stats.corrupt_files += 1
			continue
		}
		defer destroy_archive(&archive)
		for entry in archive.entries {
			stats.archive_entries += 1
			contents := archive.data[int(entry.offset):int(entry.offset) + int(entry.size)]
			switch {
			case extension_is(entry.name, ".cif"):
				cif, error := parse_cif(contents)
				if error != .None {
					if error == .Unsupported_Header {
						corpus_unsupported(&stats, entry.name, "unverified CIF header variant")
					} else {
						corpus_corrupt(&stats, entry.name, error)
					}
				} else {
					stats.cif_files += 1
					stats.cif_lines += len(cif.lines)
				}
				destroy_cif(&cif)
			case extension_is(entry.name, ".pcx"):
				image, error := parse_pcx(contents)
				if error != .None {
					if error == .Unsupported_Header {
						corpus_unsupported(&stats, entry.name, "unverified PCX variant")
					} else {
						corpus_corrupt(&stats, entry.name, error)
					}
				} else {
					stats.pcx_files += 1
					stats.pcx_pixels += len(image.pixels)
				}
				destroy_pcx(&image)
			case extension_is(entry.name, ".bmp"):
				image, error := parse_bmp(contents)
				if error != .None {
					if error == .Unsupported_Header {
						corpus_unsupported(&stats, entry.name, "unverified BMP variant")
					} else {
						corpus_corrupt(&stats, entry.name, error)
					}
				} else {
					stats.bmp_files += 1
					stats.bmp_pixels += len(image.pixels)
				}
				destroy_bmp(&image)
			case extension_is(entry.name, ".bmd"):
				library, error := parse_bmd(contents)
				if error != .None {
					if error == .Unsupported_Header {
						corpus_unsupported(&stats, entry.name, "unverified BMD version or flags")
					} else {
						corpus_corrupt(&stats, entry.name, error)
					}
				} else {
					stats.bmd_files += 1
					stats.bmd_sprites += len(library.sprites)
					stats.bmd_rows += int(library.row_count)
				}
				destroy_bmd(&library)
			case extension_is(entry.name, ".fnt"):
				font, error := parse_fnt(contents)
				if error != .None {
					if error == .Unsupported_Header {
						corpus_unsupported(&stats, entry.name, "unverified FNT header variant")
					} else {
						corpus_corrupt(&stats, entry.name, error)
					}
				} else {
					stats.fnt_files += 1
					stats.fnt_rows += int(font.row_count)
					for glyph in font.glyphs {
						if glyph.encoding != 0 {
							stats.fnt_glyphs += 1
						}
					}
				}
				destroy_fnt(&font)
			case extension_is(entry.name, ".tab"):
				table, error := parse_language_table(contents)
				defer destroy_language_table(&table)
				if error != .None {
					if error == .Unsupported_Header {
						corpus_unsupported(&stats, entry.name, "unverified language-table header variant")
					} else {
						corpus_corrupt(&stats, entry.name, error)
					}
				} else {
					stats.language_tables += 1
					stats.language_strings += len(table.entries)
				}
			case extension_is(entry.name, ".map"):
				parsed, error := parse_map(contents)
				if error == .Unsupported_Version {
					corpus_unsupported(&stats, entry.name, "legacy map version requires further analysis")
				} else if error != .None {
					corpus_corrupt(&stats, entry.name, error)
				} else {
					validation, validation_error := validate_map(&parsed)
					if validation_error != .None {
						corpus_corrupt(&stats, entry.name, validation_error)
					} else {
						stats.map_files += 1
						stats.map_layers += validation.layers
						stats.map_placements += validation.placements
						corpus_count_map_family(&stats, entry.name)
					}
				}
				destroy_map(&parsed)
			case extension_is(entry.name, ".cdf"):
				if entry_name_equal(entry.name, "data_v/ve_graphics/remaptables/remaptables.cdf") {
					remaps, error := parse_cdf_remaps(contents)
					defer destroy_cdf_remaps(&remaps)
					if error != .None {
						corpus_corrupt(&stats, entry.name, error)
					} else {
						stats.cdf_remap_files += 1
						stats.remap_tables += len(remaps.tables)
						stats.remap16_tables += len(remaps.derived)
					}
				} else {
					corpus_unsupported(&stats, entry.name, "unestablished serialized CDF record variant")
				}
			case:
				// Do not claim to have examined formats for which no reader exists.
				stats.other_entries += 1
			}
		}
	}
	run_semantic_checks(installation, &stats)
	fmt.printfln(
		"Checked %d archive entries: %d CIF (%d lines), %d PCX (%d pixels), %d BMP (%d pixels), %d BMD (%d sprites, %d rows), %d FNT (%d glyphs, %d rows)",
		stats.archive_entries, stats.cif_files, stats.cif_lines, stats.pcx_files, stats.pcx_pixels,
		stats.bmp_files, stats.bmp_pixels, stats.bmd_files, stats.bmd_sprites, stats.bmd_rows, stats.fnt_files, stats.fnt_glyphs, stats.fnt_rows,
	)
	fmt.printfln(
		"Remaps: %d CDF files, %d base tables, %d derived 16-bit tables; declarations cross-validated",
		stats.cdf_remap_files, stats.remap_tables, stats.remap16_tables,
	)
	fmt.printfln(
		"Terrain: %d patterns, %d transitions, %d transition definitions; %d atlas images validated; %d unresolved original group references",
		stats.terrain_patterns, stats.terrain_transitions, stats.terrain_definitions, stats.terrain_atlases, stats.terrain_unresolved,
	)
	fmt.printfln(
		"Animations: %d declarations, %d frames; %d directly resolved; %d unresolved original references",
		stats.animations, stats.animation_frames, stats.resolved_animations, stats.unresolved_animations,
	)
	fmt.printfln(
		"GUI: %d screens, %d controls, %d layouts, %d sprite parts, %d palette/remap image references",
		stats.gui_screens, stats.gui_controls, stats.gui_layouts, stats.gui_sprite_parts, stats.gui_palette_refs,
	)
	fmt.printfln(
		"Language tables: %d supported, %d original byte strings, exactly indexed and NUL-terminated",
		stats.language_tables, stats.language_strings,
	)
	fmt.printfln(
		"Missions: %d scripts, %d placed houses (%d unresolved), %d placed creatures (%d drawable, %d using the 100+index animal ids, %d unmapped, %d unresolved), %d unmodelled script commands",
		stats.mission_files, stats.mission_houses, stats.mission_houses_unresolved,
		stats.mission_creatures, stats.mission_creatures_drawn, stats.mission_creatures_offset,
		stats.mission_creatures_unmapped, stats.mission_creatures_unresolved, stats.mission_unmodelled_commands,
	)
	fmt.printfln(
		"Map landscapes: %d resolved names, %d unresolved names, %d out-of-range frame references",
		stats.map_landscape_names, stats.map_landscape_unresolved, stats.map_frame_overflows,
	)
	fmt.printfln(
		"Map families: %d campaign missions, %d free, %d multiplayer, %d scenarios, %d islands",
		stats.map_campaigns, stats.map_free, stats.map_multiplayer, stats.map_scenarios, stats.map_islands,
	)
	fmt.printfln(
		"Maps: %d supported, %d compressed layers, %d landscape placements; %d unsupported; %d corrupt; %d entries in other/unexamined formats",
		stats.map_files, stats.map_layers, stats.map_placements, stats.unsupported_files,
		stats.corrupt_files, stats.other_entries,
	)
	return stats, stats.corrupt_files == 0
}
