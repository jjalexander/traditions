package cultures

import "core:fmt"
import "core:strings"

installation_archive :: proc(installation: ^Installation, name: string) -> (Archive, Archive_Error) {
	for path in installation.archive_paths {
		if extension_is(path, name) {
			return load_archive(path)
		}
	}
	return Archive{}, .Unreadable_File
}

short_asset_name :: proc(name: string) -> string {
	start := 0
	for c, i in name {
		if c == '/' || c == '\\' {
			start = i + 1
		}
	}
	return name[start:]
}

animation_library_name_equal :: proc(entry_name, reference: string) -> bool {
	entry := short_asset_name(entry_name)
	expected := short_asset_name(reference)
	if extension_is(entry, ".bmd") {
		entry = entry[:len(entry) - 4]
	}
	if extension_is(expected, ".bmd") {
		expected = expected[:len(expected) - 4]
	}
	return entry_name_equal(entry, expected)
}

// animation_frames_available reports whether every frame an animation declares exists in its
// installed library. Declarations that point past their library mean this installation does not
// ship that art. A library's records start at its header's first bob: Base_Charakter_2_packed
// starts at 2800, so the Indianer variants' frame 7144 is its record 4344.
animation_frames_available :: proc(archive: ^Archive, cache: ^[dynamic]Named_Bmd, animation: ^Animation) -> bool {
	index, found, error := find_animation_library(archive, cache, animation.bob_library)
	if error != .None || !found { return false }
	return animation_bobs_in_library(animation, &cache[index].library)
}

// mission_walk_art_available validates a creature's stand animation and every direction its
// walk type declares, so a mission is either fully drawable or reported.
mission_walk_art_available :: proc(animations: ^Animation_Set, walks: ^Walk_Set, archive: ^Archive, cache: ^[dynamic]Named_Bmd, walk_type: string) -> bool {
	walk, walk_found := find_walk_type(walks, walk_type)
	if !walk_found { return false }
	names := [8]string{
		walk.horizontal[0], walk.horizontal[1], walk.horizontal[2],
		walk.horizontal[3], walk.horizontal[4], walk.horizontal[5],
		walk.vertical[0], walk.vertical[1],
	}
	for name in names {
		if name == "" { continue }
		found := false
		for &animation in animations.animations {
			if !strings.equal_fold(animation.name, name) { continue }
			if !animation_frames_available(archive, cache, &animation) { return false }
			found = true
			break
		}
		if !found { return false }
	}
	return true
}

find_animation_library :: proc(archive: ^Archive, cache: ^[dynamic]Named_Bmd, reference: string) -> (int, bool, Graphics_Error) {
	for named, i in cache {
		if animation_library_name_equal(named.name, reference) {
			return i, true, .None
		}
	}
	for entry in archive.entries {
		if !extension_is(entry.name, ".bmd") || !animation_library_name_equal(entry.name, reference) {
			continue
		}
		library, error := parse_bmd(archive.data[int(entry.offset):int(entry.offset) + int(entry.size)])
		if error != .None {
			return 0, false, error
		}
		append(cache, Named_Bmd{name = entry.name, library = library})
		return len(cache) - 1, true, .None
	}
	return 0, false, .None
}

check_animation_semantics :: proc(installation: ^Installation, stats: ^Corpus_Stats) {
	archive, archive_error := installation_archive(installation, "data_v.lib")
	if archive_error != .None {
		stats.corrupt_files += 1
		fmt.eprintfln("CORRUPT animation archive: %v", archive_error)
		return
	}
	defer destroy_archive(&archive)
	contents, found := archive_read(&archive, "data_v/ve_graphics/creatures/z_animation_descriptions.cif")
	if !found {
		stats.corrupt_files += 1
		fmt.eprintln("CORRUPT installation: missing animation declaration CIF")
		return
	}
	set, error := parse_animations(contents)
	defer destroy_animations(&set)
	if error != .None {
		stats.corrupt_files += 1
		fmt.eprintfln("CORRUPT animation declarations: %v", error)
		return
	}
	libraries := make([dynamic]Named_Bmd)
	defer {
		for &named in libraries {
			destroy_bmd(&named.library)
		}
		delete(libraries)
	}
	stats.animations = len(set.animations)
	for &animation in set.animations {
		stats.animation_frames += len(animation.bobs)
		packed_index, packed_found, packed_error := find_animation_library(&archive, &libraries, animation.bob_library)
		if packed_error != .None || !packed_found {
			stats.corrupt_files += 1
			fmt.eprintfln("CORRUPT animation %s: packed library %s (%v, found=%v)", animation.name, animation.bob_library, packed_error, packed_found)
			continue
		}
		shadow_index := -1
		if animation.shadow_bob_library != "" {
			shadow_found: bool
			shadow_error: Graphics_Error
			shadow_index, shadow_found, shadow_error = find_animation_library(&archive, &libraries, animation.shadow_bob_library)
			if shadow_error != .None || !shadow_found {
				stats.corrupt_files += 1
				fmt.eprintfln("CORRUPT animation %s: shadow library %s (%v, found=%v)", animation.name, animation.shadow_bob_library, shadow_error, shadow_found)
				continue
			}
		}
		shadow: ^Bmd_File
		if shadow_index >= 0 {
			shadow = &libraries[shadow_index].library
		}
		reference := validate_animation(&animation, &libraries[packed_index].library, shadow)
		if reference.error == .None {
			stats.resolved_animations += 1
		} else {
			stats.unresolved_animations += 1
			fmt.printfln(
				"UNRESOLVED ANIMATION %s: %v at frame %d (%s)",
				animation.name, reference.error, reference.frame, animation.bob_library,
			)
		}
	}
}

gui_archive_path :: proc(path: string) -> string {
	if len(path) >= 5 && entry_name_equal(path[:5], "data/") {
		return path
	}
	return fmt.tprintf("data/%s", path)
}

find_gui_bmd :: proc(archive: ^Archive, cache: ^[dynamic]Named_Bmd, path: string) -> (bool, Graphics_Error) {
	for named in cache {
		if entry_name_equal(named.name, path) {
			return true, .None
		}
	}
	contents, found := archive_read(archive, gui_archive_path(path))
	if !found {
		return false, .None
	}
	library, error := parse_bmd(contents)
	if error != .None {
		return false, error
	}
	append(cache, Named_Bmd{name = path, library = library})
	return true, .None
}

// Declared GUI font names such as "Papyrus16_NoBackground" name the glyph size of
// the Papyrus face that ships as data/gui/graphics/fonts/font16.fnt; the declared
// name is not itself an archive path.
gui_papyrus_font_path :: proc(path: string) -> (string, bool) {
	low := strings.to_lower(path, context.temp_allocator)
	at := strings.index(low, "papyrus")
	if at < 0 { return "", false }
	start := at + len("papyrus")
	end := start
	for end < len(low) && low[end] >= '0' && low[end] <= '9' { end += 1 }
	if end == start { return "", false }
	return fmt.tprintf("data/gui/graphics/fonts/font%s.fnt", low[start:end]), true
}

find_gui_fnt :: proc(archive: ^Archive, cache: ^[dynamic]Named_Fnt, path: string) -> (bool, Graphics_Error) {
	for named in cache {
		if entry_name_equal(named.name, path) {
			return true, .None
		}
	}
	contents, found := archive_read(archive, gui_archive_path(path))
	if !found {
		papyrus_path, mapped := gui_papyrus_font_path(path)
		if !mapped { return false, .None }
		contents, found = archive_read(archive, papyrus_path)
		if !found { return false, .None }
	}
	font, error := parse_fnt(contents)
	if error != .None {
		return false, error
	}
	append(cache, Named_Fnt{name = path, font = font})
	return true, .None
}

check_gui_semantics :: proc(installation: ^Installation, stats: ^Corpus_Stats) {
	archive, archive_error := installation_archive(installation, "data.lib")
	if archive_error != .None {
		stats.corrupt_files += 1
		fmt.eprintfln("CORRUPT GUI archive: %v", archive_error)
		return
	}
	defer destroy_archive(&archive)
	gui_bytes, gui_found := archive_read(&archive, "data/gui/gui.cif")
	layout_bytes, layout_found := archive_read(&archive, "data/gui/layout.cif")
	if !gui_found || !layout_found {
		stats.corrupt_files += 1
		fmt.eprintln("CORRUPT installation: missing GUI or layout CIF")
		return
	}
	gui, error := parse_gui(gui_bytes, layout_bytes)
	defer destroy_gui(&gui)
	if error != .None {
		stats.corrupt_files += 1
		fmt.eprintfln("CORRUPT GUI/layout declarations: %v", error)
		return
	}
	libraries := make([dynamic]Named_Bmd)
	fonts := make([dynamic]Named_Fnt)
	defer {
		for &named in libraries {
			destroy_bmd(&named.library)
		}
		for &named in fonts {
			destroy_fnt(&named.font)
		}
		delete(libraries)
		delete(fonts)
	}
	for layout in gui.layouts {
		found, load_error := find_gui_fnt(&archive, &fonts, layout.font)
		if load_error != .None || !found {
			stats.corrupt_files += 1
			fmt.eprintfln("CORRUPT GUI font %s: %v, found=%v", layout.font, load_error, found)
			return
		}
		for part in layout.parts {
			if !part.has_sprite {
				continue
			}
			found, load_error = find_gui_bmd(&archive, &libraries, part.library)
			if load_error != .None || !found {
				stats.corrupt_files += 1
				fmt.eprintfln("CORRUPT GUI BMD %s: %v, found=%v", part.library, load_error, found)
				return
			}
		}
	}
	checked, asset_error := validate_layout_assets(gui.layouts[:], libraries[:], fonts[:])
	if asset_error != .None {
		stats.corrupt_files += 1
		fmt.eprintfln("CORRUPT GUI layout asset relationship after %d parts: %v", checked, asset_error)
		return
	}
	for section in gui.definition.sections {
		if section.kind == "GUI_SCREEN" {
			stats.gui_screens += 1
			for field in section.fields {
				if is_gui_control(field.key) {
					stats.gui_controls += 1
				}
			}
		}
		if section.kind != "REMAPTABLESET" && section.kind != "PALETTESET" {
			continue
		}
		key := "REMAPTABLE"
		if section.kind == "PALETTESET" {
			key = "PALETTE"
		}
		for field in section.fields {
			if field.key != key {
				continue
			}
			contents, found := archive_read(&archive, gui_archive_path(field.args[0]))
			if !found {
				stats.corrupt_files += 1
				fmt.eprintfln("CORRUPT GUI PCX reference %s: not found", field.args[0])
				continue
			}
			image, image_error := parse_pcx(contents)
			destroy_pcx(&image)
			if image_error != .None {
				stats.corrupt_files += 1
				fmt.eprintfln("CORRUPT GUI PCX reference %s: %v", field.args[0], image_error)
			} else {
				stats.gui_palette_refs += 1
			}
		}
	}
	stats.gui_layouts = len(gui.layouts)
	stats.gui_sprite_parts = checked
}

check_remap_semantics :: proc(installation: ^Installation, stats: ^Corpus_Stats) {
	archive, archive_error := installation_archive(installation, "data_v.lib")
	if archive_error != .None {
		stats.corrupt_files += 1
		fmt.eprintfln("CORRUPT remap archive: %v", archive_error)
		return
	}
	defer destroy_archive(&archive)
	cdf_bytes, cdf_found := archive_read(&archive, "data_v/ve_graphics/remaptables/remaptables.cdf")
	cif_bytes, cif_found := archive_read(&archive, "data_v/ve_graphics/remaptables/remaptables.cif")
	if !cdf_found || !cif_found {
		stats.corrupt_files += 1
		fmt.eprintln("CORRUPT installation: missing remap CDF or CIF")
		return
	}
	remaps, cdf_error := parse_cdf_remaps(cdf_bytes)
	defer destroy_cdf_remaps(&remaps)
	definitions, cif_error := parse_remap_definitions(cif_bytes)
	defer destroy_remap_definitions(&definitions)
	if cdf_error != .None || cif_error != .None {
		stats.corrupt_files += 1
		fmt.eprintfln("CORRUPT remap declarations/data: CDF=%v CIF=%v", cdf_error, cif_error)
		return
	}
	if validation_error := validate_remaps(&remaps, &definitions); validation_error != .None {
		stats.corrupt_files += 1
		fmt.eprintfln("CORRUPT remap CDF/CIF relationship: %v", validation_error)
	}
}

Terrain_Atlas :: struct {
	set_id: int,
	free_image, sys_image: Pcx_Image,
}

triangle_inside_atlas :: proc(triangle: Terrain_Triangle, image: ^Pcx_Image) -> bool {
	for point in triangle.points {
		if point.x < 0 || point.y < 0 || point.x >= image.width || point.y >= image.height {
			return false
		}
	}
	return true
}

check_terrain_semantics :: proc(installation: ^Installation, stats: ^Corpus_Stats) {
	archive, archive_error := installation_archive(installation, "data_v.lib")
	if archive_error != .None {
		stats.corrupt_files += 1
		fmt.eprintfln("CORRUPT terrain archive: %v", archive_error)
		return
	}
	defer destroy_archive(&archive)
	contents, found := archive_read(&archive, "data_v/ve_graphics/pattern1/patterndefs_normal.cif")
	if !found {
		stats.corrupt_files += 1
		fmt.eprintln("CORRUPT installation: missing terrain pattern definitions")
		return
	}
	terrain, error := parse_terrain(contents)
	defer destroy_terrain(&terrain)
	if error != .None {
		stats.corrupt_files += 1
		fmt.eprintfln("CORRUPT terrain declarations: %v", error)
		return
	}
	stats.terrain_patterns = len(terrain.patterns)
	stats.terrain_transitions = len(terrain.transitions)
	stats.terrain_definitions = len(terrain.transition_definitions)
	for &transition in terrain.transitions {
		resolution := resolve_terrain_transition(&terrain, &transition)
		if !resolution.source_known || !resolution.destination_known {
			stats.terrain_unresolved += 1
			fmt.printfln("UNRESOLVED TERRAIN TRANSITION %s -> %s (%s): source=%v destination=%v",
				transition.source_group, transition.destination_group, transition.name,
				resolution.source_known, resolution.destination_known)
		}
	}
	atlases := make([dynamic]Terrain_Atlas)
	defer {
		for &atlas in atlases {
			destroy_pcx(&atlas.free_image)
			destroy_pcx(&atlas.sys_image)
		}
		delete(atlases)
	}
	get_atlas :: proc(archive: ^Archive, atlases: ^[dynamic]Terrain_Atlas, set_id: int) -> (^Terrain_Atlas, bool) {
		for &atlas in atlases {
			if atlas.set_id == set_id { return &atlas, true }
		}
		atlas := Terrain_Atlas{set_id = set_id}
		free_path := fmt.tprintf("data_v/ve_graphics/textures1/free/text_%03d.pcx", set_id)
		sys_path := fmt.tprintf("data_v/ve_graphics/textures1/sys/text_%03d.pcx", set_id)
		free_bytes, free_found := archive_read(archive, free_path)
		sys_bytes, sys_found := archive_read(archive, sys_path)
		if !free_found || !sys_found { return nil, false }
		free_error: Graphics_Error
		sys_error: Graphics_Error
		atlas.free_image, free_error = parse_pcx(free_bytes)
		atlas.sys_image, sys_error = parse_pcx(sys_bytes)
		if free_error != .None || sys_error != .None {
			destroy_pcx(&atlas.free_image)
			destroy_pcx(&atlas.sys_image)
			return nil, false
		}
		append(atlases, atlas)
		return &atlases[len(atlases) - 1], true
	}
	validate_pattern :: proc(pattern: ^Pattern_Definition, atlas: ^Terrain_Atlas) -> bool {
		return triangle_inside_atlas(pattern.a, &atlas.free_image) && triangle_inside_atlas(pattern.b, &atlas.free_image) &&
			triangle_inside_atlas(pattern.a, &atlas.sys_image) && triangle_inside_atlas(pattern.b, &atlas.sys_image)
	}
	for &pattern in terrain.patterns {
		atlas, ok := get_atlas(&archive, &atlases, pattern.set_id)
		if !ok || !validate_pattern(&pattern, atlas) {
			stats.corrupt_files += 1
			fmt.eprintfln("CORRUPT terrain pattern %s set %d: missing/corrupt atlas or out-of-range triangle", pattern.name, pattern.set_id)
			return
		}
	}
	for &definition in terrain.transition_definitions {
		atlas, ok := get_atlas(&archive, &atlases, definition.set_id)
		if !ok {
			stats.corrupt_files += 1
			fmt.eprintfln("CORRUPT transition definition %s set %d: atlas unavailable", definition.name, definition.set_id)
			return
		}
		valid := true
		if definition.has_texture_triangle {
			valid = triangle_inside_atlas(definition.texture_triangle, &atlas.free_image) && triangle_inside_atlas(definition.texture_triangle, &atlas.sys_image)
		}
		if definition.has_triangles {
			for i in 0 ..< 3 {
				valid &&= triangle_inside_atlas(definition.a[i], &atlas.free_image) && triangle_inside_atlas(definition.a[i], &atlas.sys_image)
				valid &&= triangle_inside_atlas(definition.b[i], &atlas.free_image) && triangle_inside_atlas(definition.b[i], &atlas.sys_image)
			}
		}
		if !valid {
			stats.corrupt_files += 1
			fmt.eprintfln("CORRUPT transition definition %s set %d: out-of-range triangle", definition.name, definition.set_id)
			return
		}
	}
	stats.terrain_atlases = len(atlases) * 2
}

// Resolve every landscape placement name in the installed maps against
// landscapedefs.cif and check each element's declared frame range against the
// library that supplies it. Empty packed libraries declare no artwork, and a
// masked library without sprites supplies no shadow, so neither is reported as
// an overflow; anything that genuinely points past a populated library is
// printed as an UNRESOLVED original reference rather than clamped.
check_map_landscape_semantics :: proc(installation: ^Installation, stats: ^Corpus_Stats) {
	visuals, visuals_error := installation_archive(installation, "data_v.lib")
	if visuals_error != .None {
		stats.corrupt_files += 1
		fmt.eprintfln("CORRUPT landscape archive: %v", visuals_error)
		return
	}
	defer destroy_archive(&visuals)
	landscape_bytes, found := archive_read(&visuals, "data_v/ve_graphics/landscape/landscapedefs.cif")
	if !found {
		stats.corrupt_files += 1
		fmt.eprintln("CORRUPT installation: missing landscape declaration CIF")
		return
	}
	landscape, error := parse_landscape(landscape_bytes)
	defer destroy_landscape_set(&landscape)
	if error != .None {
		stats.corrupt_files += 1
		fmt.eprintfln("CORRUPT landscape declarations: %v", error)
		return
	}
	libraries := make([dynamic]Named_Bmd)
	defer {
		for &named in libraries { destroy_bmd(&named.library) }
		delete(libraries)
	}

	for archive_name in ([2]string{"data_m.lib", "data_v.lib"}) {
		maps, maps_error := installation_archive(installation, archive_name)
		if maps_error != .None {
			stats.corrupt_files += 1
			fmt.eprintfln("CORRUPT map archive %s: %v", archive_name, maps_error)
			continue
		}
		for entry in maps.entries {
			if !extension_is(entry.name, ".map") { continue }
			bytes, entry_found := archive_read(&maps, entry.name)
			if !entry_found { continue }
			parsed, map_error := parse_map(bytes)
			if map_error != .None {
				destroy_map(&parsed)
				continue
			}
			placements, nall_error := map_landscape_data(&parsed)
			if nall_error != .None {
				destroy_map(&parsed)
				continue
			}
			seen := make([]bool, len(placements.names), context.temp_allocator)
			for placement in placements.placements {
				id := int(placement.name_id)
				if id >= len(seen) || seen[id] { continue }
				seen[id] = true
				name := placements.names[id]
				stats.map_landscape_names += 1
				element_index, element_found := find_landscape(&landscape, name)
				if !element_found {
					stats.map_landscape_unresolved += 1
					fmt.printfln("UNRESOLVED LANDSCAPE %s: %s has no landscape declaration", entry.name, name)
					continue
				}
				element := landscape.elements[element_index]
				if !element.has_graphics { continue }
				packed_index, packed_found, packed_error := find_animation_library(&visuals, &libraries, element.packed_library)
				if packed_error != .None || !packed_found {
					stats.map_landscape_unresolved += 1
					fmt.printfln("UNRESOLVED LANDSCAPE %s: %s packed library %s (%v, found=%v)",
						entry.name, name, element.packed_library, packed_error, packed_found)
					continue
				}
				packed_sprites := len(libraries[packed_index].library.sprites)
				if !landscape_frame_range_valid(element.first_bob, element.elements, packed_sprites) {
					stats.map_frame_overflows += 1
					fmt.printfln("UNRESOLVED LANDSCAPE FRAMES %s: %s packed first=%d count=%d sprites=%d",
						entry.name, name, element.first_bob, element.elements, packed_sprites)
				}
				if element.masked_library == "" { continue }
				masked_index, masked_found, masked_error := find_animation_library(&visuals, &libraries, element.masked_library)
				if masked_error != .None || !masked_found {
					stats.map_landscape_unresolved += 1
					fmt.printfln("UNRESOLVED LANDSCAPE %s: %s shadow library %s (%v, found=%v)",
						entry.name, name, element.masked_library, masked_error, masked_found)
					continue
				}
				masked_sprites := len(libraries[masked_index].library.sprites)
				if !landscape_shadow_available(element.masked_library, masked_sprites) { continue }
				// A declared shadow range that does not fit the mask means the installation ships no
				// shadow art for that element; it is skipped, not reported as an unresolved frame.
				if !landscape_frame_range_valid(element.first_shadow_bob, element.elements, masked_sprites) {
					stats.map_shadow_unsupported += 1
				}
			}
			destroy_landscape(&placements)
			destroy_map(&parsed)
		}
		destroy_archive(&maps)
	}
}

// Mission scripts are gameplay files. This check only verifies that the parts
// the viewer renders resolve: the map file name, the start position, every
// placed house type through houses.cif's TempLandscape to a landscape element,
// and the count of placed creatures. Unmodelled script commands are counted so
// the reported coverage stays honest.
check_mission_semantics :: proc(installation: ^Installation, stats: ^Corpus_Stats) {
	visuals, visuals_error := installation_archive(installation, "data_v.lib")
	if visuals_error != .None { return }
	defer destroy_archive(&visuals)
	houses_bytes, houses_found := archive_read(&visuals, "data_v/ve_graphics/houses/houses.cif")
	if !houses_found {
		stats.corrupt_files += 1
		fmt.eprintln("CORRUPT installation: missing house definitions")
		return
	}
	house_set, house_error := parse_houses(houses_bytes)
	defer destroy_house_set(&house_set)
	if house_error != .None {
		stats.corrupt_files += 1
		fmt.eprintfln("CORRUPT house definitions: %v", house_error)
		return
	}
	creature_set := Creature_Set{}
	animations := Animation_Set{}
	has_creatures := false
	if creature_bytes, creature_found := archive_read(&visuals, "data_v/ve_graphics/creatures/z_creature_descriptions.cif"); creature_found {
		if parsed, parsed_error := parse_creatures(creature_bytes); parsed_error == .None {
			creature_set = parsed
			has_creatures = true
		}
	}
	defer if has_creatures { destroy_creature_set(&creature_set) }
	has_animations := false
	if animation_bytes, animation_found := archive_read(&visuals, "data_v/ve_graphics/creatures/z_animation_descriptions.cif"); animation_found {
		if parsed, parsed_error := parse_animations(animation_bytes); parsed_error == .None {
			animations = parsed
			has_animations = true
		}
	}
	defer if has_animations { destroy_animations(&animations) }
	walks := Walk_Set{}
	has_walks := false
	if walk_bytes, walk_found := archive_read(&visuals, "data_v/ve_graphics/creatures/z_walkdata_descriptions.cif"); walk_found {
		if parsed, parsed_error := parse_walk_data(walk_bytes); parsed_error == .None {
			walks = parsed
			has_walks = true
		}
	}
	defer if has_walks { destroy_walk_set(&walks) }
	landscape_bytes, landscape_found := archive_read(&visuals, "data_v/ve_graphics/landscape/landscapedefs.cif")
	if !landscape_found { return }
	landscape, landscape_error := parse_landscape(landscape_bytes)
	defer destroy_landscape_set(&landscape)
	if landscape_error != .None { return }

	libraries := make([dynamic]Named_Bmd)
	defer {
		for &named in libraries { destroy_bmd(&named.library) }
		delete(libraries)
	}
	maps, maps_error := installation_archive(installation, "data_m.lib")
	if maps_error != .None { return }
	defer destroy_archive(&maps)
	for entry in maps.entries {
		if !extension_is(entry.name, ".map") { continue }
		mission_path := fmt.tprintf("%s_a.cif", entry.name[:len(entry.name) - 4])
		bytes, found := archive_read(&maps, mission_path)
		if !found { continue }
		mission, mission_error := parse_mission(bytes)
		if mission_error != .None {
			stats.corrupt_files += 1
			fmt.printfln("UNRESOLVED MISSION %s: %v", mission_path, mission_error)
			continue
		}
		stats.mission_files += 1
		stats.mission_creatures += len(mission.creatures)
		if has_creatures && has_animations && has_walks {
			unresolved, unmapped, unsupported := 0, 0, 0
			reported_types := make([dynamic]string, context.temp_allocator)
			defer delete(reported_types)
			for creature in mission.creatures {
				type_index, type_ok := mission_creature_type_index(&creature_set, creature.creature_type)
				if !type_ok {
					unmapped += 1
					continue
				}
				creature_type, type_found := find_creature_type(&creature_set, type_index)
				if !type_found || !creature_type.has_walk_type {
					unresolved += 1
					continue
				}
				stand_index, animation_ok := creature_stand_animation(&animations, &walks, creature_type.walk_type)
				if !animation_ok {
					unresolved += 1
					continue
				}
				// Declared frames must exist in the installed libraries (first_bob ..<
				// first_bob + records); walk art outside them cannot be drawn.
				if !mission_walk_art_available(&animations, &walks, &visuals, &libraries, creature_type.walk_type) {
					unsupported += 1
					already_reported := false
					for reported in reported_types { if strings.equal_fold(reported, creature_type.name) { already_reported = true; break } }
					if !already_reported {
						append(&reported_types, strings.clone(creature_type.name, context.temp_allocator))
						fmt.printfln("UNSUPPORTED MISSION CREATURE ART %s: %s (walk animation frames beyond the installed library)", mission_path, creature_type.name)
					}
				}
			}
			stats.mission_creatures_unsupported += unsupported
			stats.mission_creatures_drawn += len(mission.creatures) - unresolved - unmapped - unsupported
			stats.mission_creatures_unmapped += unmapped
			if unresolved > 0 {
				stats.mission_creatures_unresolved += unresolved
				fmt.printfln("UNRESOLVED MISSION CREATURES %s: %d", mission_path, unresolved)
			}
		}
		stats.mission_unmodelled_commands += mission.unmodelled_commands
		for house in mission.houses {
			stats.mission_houses += 1
			house_index, house_ok := find_house(&house_set, house.house_type)
			if !house_ok || !house_set.houses[house_index].has_temp_landscape {
				stats.mission_houses_unresolved += 1
				fmt.printfln("UNRESOLVED MISSION HOUSE %s: %s", mission_path, house.house_type)
				continue
			}
			_, element_ok := find_landscape(&landscape, house_set.houses[house_index].temp_landscape)
			if !element_ok {
				stats.mission_houses_unresolved += 1
				fmt.printfln("UNRESOLVED MISSION HOUSE %s: %s landscape %s", mission_path,
					house.house_type, house_set.houses[house_index].temp_landscape)
			}
		}
		destroy_mission(&mission)
	}
}

// check_job_semantics builds the job book from the installed tables and
// cross-references it: every job number, house name and job level it uses must
// name something the data declares.
check_job_semantics :: proc(installation: ^Installation, stats: ^Corpus_Stats) {
	visuals, visuals_error := installation_archive(installation, "data_v.lib")
	if visuals_error != .None { return }
	defer destroy_archive(&visuals)
	paths := [4]string{MAP_CREATURES_PATH, MAP_HOUSES_PATH, JOB_DESCRIPTIONS_PATH, TRIBES_PATH}
	bytes: [4][]u8
	for path, i in paths {
		found: bool
		bytes[i], found = archive_read(&visuals, path)
		if !found {
			stats.corrupt_files += 1
			fmt.eprintfln("CORRUPT installation: missing job table %s", path)
			return
		}
	}
	creatures, creature_error := parse_creatures(bytes[0])
	defer destroy_creature_set(&creatures)
	houses, house_error := parse_houses(bytes[1])
	defer destroy_house_set(&houses)
	if creature_error != .None || house_error != .None { return }
	book, book_error := build_job_book(&creatures, &houses, bytes[2], bytes[3])
	defer destroy_job_book(&book)
	if book_error != .None {
		stats.corrupt_files += 1
		fmt.eprintfln("CORRUPT job tables: %v", book_error)
		return
	}
	report := check_job_book(&book, &houses, true)
	stats.job_types = len(book.types)
	stats.job_levels = len(book.levels.levels)
	stats.job_tribes = len(book.tribes.tribes)
	stats.job_workplaces = report.workplaces
	stats.job_references = report.job_references
	stats.job_unresolved_jobs = report.unresolved_jobs
	stats.job_house_references = report.house_references
	stats.job_unresolved_houses = report.unresolved_houses
	stats.job_unresolved_levels = report.unresolved_levels
	rules := job_rules_report(&book, 0, true)
	stats.job_certificate_trades = rules.certificate_trades
	stats.job_starting_trades = rules.starting_trades
	stats.job_learnable_trades = rules.learnable_trades
	stats.job_single_source_trades = rules.single_source_trades
	stats.job_unemployed_trades = rules.unemployed_trades
	stats.job_allowed_houses = rules.allowed_houses
	stats.job_reachable_houses = rules.reachable_houses

	// Every person's job must resolve a look, because a settler who changes trade
	// is drawn as the new job's creature type.
	animation_bytes, animation_found := archive_read(&visuals, MAP_ANIMATIONS_PATH)
	walk_bytes, walk_found := archive_read(&visuals, MAP_WALK_DATA_PATH)
	if animation_found && walk_found {
		animations, animation_error := parse_animations(animation_bytes)
		defer destroy_animations(&animations)
		walks, walk_error := parse_walk_data(walk_bytes)
		defer destroy_walk_set(&walks)
		if animation_error == .None && walk_error == .None {
			for &job_type, i in book.types {
				if job_type.flags & MASTER_TYPE_HUMAN == 0 { continue }
				stats.job_people_types += 1
				creature := &creatures.types[i]
				if creature.has_walk_type {
					if _, ok := creature_stand_animation(&animations, &walks, creature.walk_type); ok { continue }
				}
				stats.job_unresolved_looks += 1
				fmt.printfln("UNRESOLVED JOB LOOK %s (job %d)", job_type.name, job_type.job)
			}
		}
	}

	// Seed a job session from every mission script the viewer can start: the
	// `<map>_a.cif` beside a map, or `<map>.cif` for the tutorials.
	maps, maps_error := installation_archive(installation, "data_m.lib")
	if maps_error != .None { return }
	defer destroy_archive(&maps)
	goods: Good_Set
	has_goods := false
	if goods_bytes, goods_found := archive_read(&visuals, GOODS_PATH); goods_found {
		parsed, goods_error := parse_goods(goods_bytes)
		if goods_error == .None { goods, has_goods = parsed, true } else {
			destroy_good_set(&parsed)
			stats.corrupt_files += 1
			fmt.eprintfln("CORRUPT goods table: %v", goods_error)
		}
	}
	defer if has_goods { destroy_good_set(&goods) }
	stats.goods = len(goods.goods)
	// Scripted warriors get their tribe's job as the game gives them (tribe_warriors.odin).
	check_tribes, check_tribes_error := parse_tribes(bytes[3])
	defer destroy_tribe_set(&check_tribes)
	for entry in maps.entries {
		if !extension_is(entry.name, ".map") { continue }
		stem := entry.name[:len(entry.name) - 4]
		script, found := archive_read(&maps, fmt.tprintf("%s_a.cif", stem))
		if !found { script, found = archive_read(&maps, fmt.tprintf("%s.cif", stem)) }
		if !found { continue }
		mission, mission_error := parse_mission(script)
		if mission_error != .None {
			destroy_mission(&mission)
			continue
		}
		if check_tribes_error == .None { mission_apply_tribe_jobs(&mission, &check_tribes) }
		session: Job_Session
		session_error := begin_job_session(&session, &mission, &creatures, &houses, bytes[2], bytes[3])
		if session_error == .None {
			setup := session.report
			stats.job_mission_scripts += 1
			stats.job_settlers += setup.settlers
			stats.job_masters += setup.masters
			stats.job_scripted_work += setup.scripted_work
			stats.job_scripted_fitting += setup.scripted_fitting
			stats.job_unmatched_cells += setup.unmatched_cells
			stats.job_ambiguous_cells += setup.ambiguous_cells
			stats.job_forbidden_jobs += setup.forbidden_jobs
			stats.job_forbidden_houses += setup.forbidden_houses
			stats.job_allowed_houses_by_script += setup.allowed_houses
			stats.job_tribe_commands += setup.tribe_commands
			stats.job_ignored_commands += setup.ignored_commands
			if setup.unmatched_cells > 0 || setup.ambiguous_cells > 0 || setup.ignored_commands > 0 {
				fmt.printfln("UNRESOLVED JOB SCRIPT %s: %d unmatched work cells, %d ambiguous, %d ignored commands",
					entry.name, setup.unmatched_cells, setup.ambiguous_cells, setup.ignored_commands)
			}
			if has_goods {
				economy: Economy
				begin_economy(&economy, &session, &mission, &houses, &goods)
				stock := economy.report
				total := &stats.economy_stock
				total.storages += stock.storages
				total.workshops += stock.workshops
				total.stock_commands += stock.stock_commands
				total.stock_applied += stock.stock_applied
				total.dropped_goods += stock.dropped_goods
				total.clamped += stock.clamped
				total.unknown_goods += stock.unknown_goods
				total.unmatched_cells += stock.unmatched_cells
				total.ignored += stock.ignored
				if stock.unknown_goods > 0 || stock.unmatched_cells > 0 || stock.dropped_goods > 0 {
					fmt.printfln("UNRESOLVED STOCK SCRIPT %s: %d unknown goods, %d unmatched cells, %d goods a house does not store",
						entry.name, stock.unknown_goods, stock.unmatched_cells, stock.dropped_goods)
				}
				destroy_economy(&economy)
			}
		}
		destroy_job_session(&session)
		destroy_mission(&mission)
	}
}

run_semantic_checks :: proc(installation: ^Installation, stats: ^Corpus_Stats) {
	check_animation_semantics(installation, stats)
	check_mission_semantics(installation, stats)
	check_job_semantics(installation, stats)
	check_map_landscape_semantics(installation, stats)
	check_remap_semantics(installation, stats)
	check_terrain_semantics(installation, stats)
	check_gui_semantics(installation, stats)
}
