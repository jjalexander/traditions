package cultures

import "core:fmt"
import "core:strings"

// Mission text files hold the strings a mission shows: its title, goals and the
// names `SetCreatureName <x> <y> <id>` gives to placed people. The script names
// the file in its Control section as `TextFile "data_m\<mission>_txt.ini"`; the
// archive holds it as `data_m\<mission>_txt.cif`. In its `text` section each
// `sn <id> "<text>"` line sets an id and every following `s "<text>"` line
// takes the next one. Other sections and keys are counted, not read.

Mission_Texts :: struct {
	definition:        Definition,
	texts:             map[int]string,
	unmodelled_fields: int,
}

destroy_mission_texts :: proc(texts: ^Mission_Texts) {
	if texts == nil { return }
	delete(texts.texts)
	destroy_definition(&texts.definition)
	texts^ = Mission_Texts{}
}

parse_mission_texts :: proc(data: []u8, allocator := context.allocator) -> (Mission_Texts, Definition_Error) {
	definition, definition_error := parse_definition(data, allocator)
	if definition_error != .None { return Mission_Texts{}, definition_error }
	texts := Mission_Texts{definition = definition, texts = make(map[int]string, allocator = allocator)}
	success := false
	defer if !success {
		delete(texts.texts)
		destroy_definition(&texts.definition)
	}
	for &section in texts.definition.sections {
		if !entry_name_equal(section.kind, "text") {
			texts.unmodelled_fields += len(section.fields)
			continue
		}
		next, has_next := 0, false
		for field in section.fields {
			switch field.key {
			case "sn":
				if len(field.args) != 2 { return Mission_Texts{}, .Invalid_Field }
				id, ok := definition_integer(field.args[0])
				if !ok || id < 0 { return Mission_Texts{}, .Invalid_Field }
				texts.texts[id] = field.args[1]
				next, has_next = id + 1, true
			case "s":
				if len(field.args) != 1 || !has_next { return Mission_Texts{}, .Invalid_Field }
				texts.texts[next] = field.args[0]
				next += 1
			case:
				texts.unmodelled_fields += 1
			}
		}
	}
	success = true
	return texts, .None
}

mission_text :: proc(texts: ^Mission_Texts, id: int) -> (string, bool) {
	if texts == nil { return "", false }
	text, ok := texts.texts[id]
	return text, ok
}

// mission_text_path returns the archive path of the script's text file, with
// forward slashes and the `.cif` extension the archive uses.
mission_text_path :: proc(mission: ^Mission_Definition, allocator := context.allocator) -> (string, bool) {
	for line in mission.cif.lines {
		if line.kind != 2 { continue }
		tokens, count, ok := mission_tokens(line.text)
		if !ok || count != 2 || !entry_name_equal(tokens[0], "TextFile") { continue }
		path := tokens[1]
		if !extension_is(path, ".ini") || len(path) <= 4 { return "", false }
		stem, _ := strings.replace_all(path[:len(path) - 4], "\\", "/", context.temp_allocator)
		return fmt.aprintf("%s.cif", stem, allocator = allocator), true
	}
	return "", false
}
