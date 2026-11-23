package cultures

import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"

// MVP content lives in our own folder structure, not in the installation's text
// files: one directory per tutorial under mvp/tutorials, each declaring the map it
// plays. The installation is still required for the map, its art and its mission
// script, but the list itself is ours.
//
// tutorial.cif is a plain text file of `key: value` lines (a `#` starts a comment).
// The binary CIF container the installation uses is not needed for our own content,
// so this format is deliberately simple and is parsed strictly: unknown keys and
// missing required keys are reported for that directory instead of being guessed.

MVP_TUTORIALS_DIR :: "mvp/tutorials"
MVP_SCENARIOS_DIR :: "mvp/scenarios"
MVP_FREEPLAY_DIR :: "mvp/freeplay"
MVP_TUTORIAL_FILE :: "tutorial.cif"

Mvp_Error :: enum {
	None,
	Unreadable,
	Malformed_Line,
	Unknown_Key,
	Missing_Name,
	Missing_Map,
}

mvp_error_text :: proc(error: Mvp_Error) -> string {
	switch error {
	case .None: return "ok"
	case .Unreadable: return "file could not be read"
	case .Malformed_Line: return "line is not `key: value`"
	case .Unknown_Key: return "unknown key"
	case .Missing_Name: return "missing name"
	case .Missing_Map: return "missing map"
	}
	return "unknown error"
}

// parse_mvp_tutorial reads one declarative record. Values may be quoted; the quotes
// are stripped.
parse_mvp_tutorial :: proc(bytes: []u8, allocator := context.allocator) -> (row: Gui_Scenario_Row, error: Mvp_Error) {
	text := string(bytes)
	line_start := 0
	for index := 0; index <= len(text); index += 1 {
		if index < len(text) && text[index] != u8(10) { continue }
		line := strings.trim_space(text[line_start:index])
		line_start = index + 1
		if line == "" || line[0] == '#' { continue }
		colon := strings.index_byte(line, ':')
		if colon <= 0 { return {}, .Malformed_Line }
		key := strings.to_lower(strings.trim_space(line[:colon]), context.temp_allocator)
		value := strings.trim_space(line[colon + 1:])
		if len(value) >= 2 && value[0] == '"' && value[len(value) - 1] == '"' {
			value = value[1:len(value) - 1]
		}
		switch key {
		case "name":
			row.name = strings.clone(value, allocator)
		case "description":
			row.description = strings.clone(value, allocator)
		case "map":
			row.map_path = strings.clone(value, allocator)
		case "preview":
			row.preview_path = strings.clone(value, allocator)
		case:
			return {}, .Unknown_Key
		}
	}
	if row.name == "" { return {}, .Missing_Name }
	if row.map_path == "" { return {}, .Missing_Map }
	return row, .None
}

// load_mvp_rows reads one MVP content directory (mvp/tutorials, mvp/scenarios) in
// sorted directory order. A directory that fails to parse is reported and skipped;
// the rest of the list still loads.
load_mvp_rows :: proc(directory: string, family: Gui_Row_Family, allocator := context.allocator) -> [dynamic]Gui_Scenario_Row {
	rows := make([dynamic]Gui_Scenario_Row, 0, 8, allocator)
	entries, directory_error := os.read_all_directory_by_path(directory, context.temp_allocator)
	if directory_error != nil { return rows }

	directories := make([dynamic]string, 0, len(entries), context.temp_allocator)
	for entry in entries {
		if entry.type != .Directory { continue }
		append(&directories, entry.name)
	}
	slice.sort(directories[:])

	for name in directories {
		path := fmt.aprintf("%s/%s", directory, name)
		file := fmt.aprintf("%s/%s", path, MVP_TUTORIAL_FILE)
		bytes, read_error := os.read_entire_file(file, context.temp_allocator)
		if read_error != nil {
			fmt.eprintfln("MVP: %s has no readable %s", path, MVP_TUTORIAL_FILE)
			continue
		}
		row, parse_error := parse_mvp_tutorial(bytes, allocator)
		row.family = family
		if parse_error != .None {
			fmt.eprintfln("MVP: %s rejected: %s", file, mvp_error_text(parse_error))
			continue
		}
		row.source = strings.clone(path, allocator)
		append(&rows, row)
	}
	return rows
}

destroy_mvp_rows :: proc(rows: ^[dynamic]Gui_Scenario_Row) {
	for &row in rows {
		delete(row.name)
		delete(row.description)
		delete(row.source)
		delete(row.map_path)
		delete(row.preview_path)
	}
	delete(rows^)
}
