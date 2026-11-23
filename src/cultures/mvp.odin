package cultures

import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"

// MVP content lives in our own folder structure, not in the installation's text
// files: one directory per tutorial under mvp/tutorials, each declaring the map it
// plays. The installation is still required for the map, its art and its mission
// script, but the list itself is ours.

MVP_TUTORIALS_DIR :: "mvp/tutorials"
MVP_TUTORIAL_FILE :: "tutorial.cif"

mvp_field :: proc(definition: ^Definition, key: string) -> string {
	for &section in definition.sections {
		for &field in section.fields {
			if len(field.args) >= 1 && entry_name_equal(field.key, key) { return field.args[0] }
		}
	}
	return ""
}

// load_mvp_tutorials reads mvp/tutorials in sorted directory order. Name and Map are
// required; a directory missing either is reported and skipped, never guessed at.
load_mvp_tutorials :: proc(allocator := context.allocator) -> [dynamic]Gui_Scenario_Row {
	rows := make([dynamic]Gui_Scenario_Row, 0, 8, allocator)
	entries, directory_error := os.read_all_directory_by_path(MVP_TUTORIALS_DIR, context.temp_allocator)
	if directory_error != nil { return rows }

	directories := make([dynamic]string, 0, len(entries), context.temp_allocator)
	for entry in entries {
		if entry.type != .Directory { continue }
		append(&directories, entry.name)
	}
	slice.sort(directories[:])

	for directory in directories {
		path := fmt.aprintf("%s/%s", MVP_TUTORIALS_DIR, directory)
		file := fmt.aprintf("%s/%s", path, MVP_TUTORIAL_FILE)
		bytes, read_error := os.read_entire_file(file, context.temp_allocator)
		if read_error != nil {
			fmt.eprintfln("MVP: %s has no %s", path, MVP_TUTORIAL_FILE)
			continue
		}
		definition, parse_error := parse_definition(bytes)
		if parse_error != .None {
			fmt.eprintfln("MVP: %s rejected (%v)", file, parse_error)
			continue
		}
		name := mvp_field(&definition, "Name")
		map_path := mvp_field(&definition, "Map")
		description := mvp_field(&definition, "Description")
		preview := mvp_field(&definition, "Preview")
		destroy_definition(&definition)
		if name == "" || map_path == "" {
			fmt.eprintfln("MVP: %s needs Name and Map", file)
			continue
		}
		append(&rows, Gui_Scenario_Row{
			name = strings.clone(name, allocator),
			description = strings.clone(description, allocator),
			source = strings.clone(path, allocator),
			map_path = strings.clone(map_path, allocator),
			preview_path = strings.clone(preview, allocator),
			is_tutorial = true,
		})
	}
	return rows
}
