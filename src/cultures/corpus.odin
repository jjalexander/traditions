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
	mission_creatures_unmapped: int,
	mission_creatures_unresolved: int,
	mission_creatures_unsupported: int,
	mission_unmodelled_commands: int,
	job_types:             int,
	job_levels:            int,
	job_tribes:            int,
	job_workplaces:        int,
	job_references:        int,
	job_unresolved_jobs:   int,
	job_house_references:  int,
	job_unresolved_houses: int,
	job_unresolved_levels: int,
	job_certificate_trades: int,
	job_starting_trades:   int,
	job_learnable_trades:  int,
	job_single_source_trades: int,
	job_unemployed_trades: int,
	job_allowed_houses:    int,
	job_reachable_houses:  int,
	job_people_types:      int,
	job_unresolved_looks:  int,
	job_mission_scripts:   int,
	job_settlers:          int,
	job_masters:           int,
	job_scripted_work:     int,
	job_scripted_fitting:  int,
	job_unmatched_cells:   int,
	job_ambiguous_cells:   int,
	job_forbidden_jobs:    int,
	job_forbidden_houses:  int,
	job_allowed_houses_by_script: int,
	job_tribe_commands:    int,
	job_ignored_commands:  int,
	// The economy seeded from the same scripts (economy.odin).
	goods:                 int,
	economy_stock:         Economy_Report,
	map_landscape_names:   int,
	map_landscape_unresolved: int,
	map_frame_overflows:   int,
	map_shadow_unsupported: int,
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

// corpus_extension returns the lowercase extension including the dot, used to
// group entries whose formats have no reader yet. It never claims semantics.
Corpus_Extension_Count :: struct {
	extension: string,
	count:     int,
}

corpus_extension :: proc(name: string) -> string {
	dot := -1
	for c, i in name {
		if c == '.' { dot = i }
		if c == '/' || c == '\\' { dot = -1 }
	}
	if dot < 0 || dot + 1 >= len(name) { return "(no extension)" }
	extension := name[dot:]
	buffer := make([]u8, len(extension), context.temp_allocator)
	for c, i in extension {
		lower := c
		if c >= 'A' && c <= 'Z' { lower = c + 32 }
		buffer[i] = u8(lower)
	}
	return string(buffer)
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
	other_extensions := make(map[string]int)
	defer delete(other_extensions)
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
					reason := "legacy map version requires further analysis"
					if len(contents) >= 2 {
						reason = fmt.tprintf("unsupported map version %d requires further analysis", read_u16(contents, 0))
					}
					corpus_unsupported(&stats, entry.name, reason)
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
				other_extensions[corpus_extension(entry.name)] += 1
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
		"Missions: %d scripts, %d placed houses (%d unresolved), %d placed creatures by job number (%d drawable, %d unmapped, %d unresolved, %d without installed art), %d unmodelled script commands",
		stats.mission_files, stats.mission_houses, stats.mission_houses_unresolved,
		stats.mission_creatures, stats.mission_creatures_drawn,
		stats.mission_creatures_unmapped, stats.mission_creatures_unresolved, stats.mission_creatures_unsupported,
		stats.mission_unmodelled_commands,
	)
	fmt.printfln(
		"Jobs: %d job types, %d job levels, %d tribes, %d workplaces; %d job references (%d unresolved), %d house references (%d unresolved), %d unresolved job levels",
		stats.job_types, stats.job_levels, stats.job_tribes, stats.job_workplaces,
		stats.job_references, stats.job_unresolved_jobs, stats.job_house_references, stats.job_unresolved_houses,
		stats.job_unresolved_levels,
	)
	fmt.printfln(
		"Job rules: %d trades with a certificate, %d open from the start, %d opened by a job (%d by exactly one, %d employed by no house); tribe 0 opens %d of %d allowed houses once every certificate is held; %d people's jobs (%d without a look)",
		stats.job_certificate_trades, stats.job_starting_trades, stats.job_learnable_trades, stats.job_single_source_trades,
		stats.job_unemployed_trades, stats.job_reachable_houses, stats.job_allowed_houses,
		stats.job_people_types, stats.job_unresolved_looks,
	)
	fmt.printfln(
		"Mission jobs: %d scripts, %d settlers (%d placed as masters), %d scripted workplaces (%d fit the job, %d cells unmatched, %d ambiguous), %d forbidden jobs, %d forbidden houses, %d allowed houses, %d tribe commands, %d ignored commands",
		stats.job_mission_scripts, stats.job_settlers, stats.job_masters,
		stats.job_scripted_work, stats.job_scripted_fitting, stats.job_unmatched_cells, stats.job_ambiguous_cells,
		stats.job_forbidden_jobs, stats.job_forbidden_houses, stats.job_allowed_houses_by_script,
		stats.job_tribe_commands, stats.job_ignored_commands,
	)
	fmt.printfln(
		"Economy: %d goods; the scripts place %d storage buildings and %d workshops; %d AddHouseStock commands (%d applied, %d clamped to a store's capacity, %d dropped for a good the house does not store, %d unknown goods, %d unmatched cells, %d ignored)",
		stats.goods, stats.economy_stock.storages, stats.economy_stock.workshops,
		stats.economy_stock.stock_commands, stats.economy_stock.stock_applied, stats.economy_stock.clamped,
		stats.economy_stock.dropped_goods, stats.economy_stock.unknown_goods, stats.economy_stock.unmatched_cells, stats.economy_stock.ignored,
	)
	fmt.printfln(
		"Map landscapes: %d resolved names, %d unresolved names, %d out-of-range frame references, %d placed elements without installed shadow art",
		stats.map_landscape_names, stats.map_landscape_unresolved, stats.map_frame_overflows, stats.map_shadow_unsupported,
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
	if len(other_extensions) > 0 {
		groups := make([dynamic]Corpus_Extension_Count, context.temp_allocator)
		for extension, count in other_extensions {
			append(&groups, Corpus_Extension_Count{extension = extension, count = count})
		}
		// Largest groups first, then by name so the line is stable.
		for i in 1 ..< len(groups) {
			value := groups[i]
			j := i
			for j > 0 {
				a := groups[j - 1]
				if a.count > value.count || (a.count == value.count && a.extension < value.extension) { break }
				groups[j] = groups[j - 1]
				j -= 1
			}
			groups[j] = value
		}
		fmt.printf("Other formats:")
		for group in groups {
			fmt.printf(" %d %s", group.count, group.extension)
		}
		fmt.println()
	}
	return stats, stats.corrupt_files == 0
}
