package cultures

import "core:fmt"
import "core:strconv"
import "core:strings"

// A small, strict reader for the YAML subset our own config files use
// (config/*.yaml): nested maps by indentation, plain or double-quoted scalars,
// inline lists `[a, b, c]` of scalars, and `#` comments. Anything else (tabs,
// block lists `- x`, anchors, multi-line strings, a key without a value) is an
// error with its line, never a guess.
//
// The tree's strings slice the source text, which the caller keeps alive.
//
// Config_Reader turns a tree into a struct that already holds its built-in
// defaults: each typed getter overwrites a field only when the key is present
// and valid, and records a warning (file, line, key, what was wrong) otherwise.
// A missing file, a missing key or a bad value therefore all leave the
// default. The same pattern serves any config, not only combat.

Yaml_Kind :: enum u8 {
	Scalar,
	List,
	Map,
}

Yaml_Node :: struct {
	kind:     Yaml_Kind,
	// A scalar's text, quotes removed.
	text:     string,
	quoted:   bool,
	line:     int,
	// A map's keys, in file order, and the values beside them; a list's items.
	keys:     [dynamic]string,
	children: [dynamic]Yaml_Node,
}

Yaml_Error :: enum {
	None,
	Tab_Indent,
	Bad_Indent,
	Missing_Colon,
	Empty_Key,
	Duplicate_Key,
	Missing_Value,
	Bad_Quote,
	Bad_List,
	Unsupported,
}

@(private = "file")
Yaml_Line :: struct {
	indent:  int,
	content: string,
	number:  int,
}

destroy_yaml :: proc(node: ^Yaml_Node) {
	if node == nil { return }
	for &child in node.children { destroy_yaml(&child) }
	delete(node.keys)
	delete(node.children)
	node^ = Yaml_Node{}
}

// parse_yaml reads a document whose top level is a map. On error, `line` is the
// 1-based line at fault.
parse_yaml :: proc(text: string, allocator := context.allocator) -> (root: Yaml_Node, error: Yaml_Error, line: int) {
	lines := make([dynamic]Yaml_Line, context.temp_allocator)
	rest := text
	number := 0
	for len(rest) > 0 || number == 0 {
		number += 1
		end := strings.index_byte(rest, '\n')
		raw := rest
		if end >= 0 { raw, rest = rest[:end], rest[end + 1:] } else { rest = "" }
		raw = strings.trim_right(raw, "\r")
		indent := 0
		for indent < len(raw) && (raw[indent] == ' ' || raw[indent] == '\t') {
			if raw[indent] == '\t' { return {}, .Tab_Indent, number }
			indent += 1
		}
		content, ok := yaml_strip_comment(raw[indent:])
		if !ok { return {}, .Bad_Quote, number }
		content = strings.trim_right(content, " ")
		if content == "" { continue }
		append(&lines, Yaml_Line{indent = indent, content = content, number = number})
		if len(rest) == 0 { break }
	}
	root = Yaml_Node{kind = .Map, keys = make([dynamic]string, allocator), children = make([dynamic]Yaml_Node, allocator)}
	if len(lines) == 0 { return root, .None, 0 }
	if lines[0].indent != 0 { destroy_yaml(&root); return {}, .Bad_Indent, lines[0].number }
	index := 0
	error, line = yaml_parse_map(lines[:], &index, 0, &root, allocator)
	if error == .None && index < len(lines) { error, line = .Bad_Indent, lines[index].number }
	if error != .None { destroy_yaml(&root); return {}, error, line }
	return root, .None, 0
}

// yaml_strip_comment drops a `#` comment that starts the line or follows a
// space, outside double quotes.
@(private = "file")
yaml_strip_comment :: proc(text: string) -> (string, bool) {
	quoted := false
	for i in 0 ..< len(text) {
		switch text[i] {
		case '"': quoted = !quoted
		case '#': if !quoted && (i == 0 || text[i - 1] == ' ') { return text[:i], true }
		}
	}
	return text, !quoted
}

@(private = "file")
yaml_parse_map :: proc(lines: []Yaml_Line, index: ^int, indent: int, node: ^Yaml_Node, allocator := context.allocator) -> (Yaml_Error, int) {
	for index^ < len(lines) {
		entry := lines[index^]
		if entry.indent < indent { return .None, 0 }
		if entry.indent > indent { return .Bad_Indent, entry.number }
		if strings.has_prefix(entry.content, "- ") || entry.content == "-" || entry.content[0] == '&' || entry.content[0] == '*' || entry.content[0] == '|' || entry.content[0] == '>' {
			return .Unsupported, entry.number
		}
		key, value: string
		if entry.content[0] == '"' {
			close := strings.index_byte(entry.content[1:], '"')
			if close < 0 { return .Bad_Quote, entry.number }
			key = entry.content[1:close + 1]
			after := strings.trim_left(entry.content[close + 2:], " ")
			if !strings.has_prefix(after, ":") { return .Missing_Colon, entry.number }
			value = strings.trim_space(after[1:])
		} else {
			colon := strings.index(entry.content, ": ")
			if colon < 0 && strings.has_suffix(entry.content, ":") { colon = len(entry.content) - 1 }
			if colon < 0 { return .Missing_Colon, entry.number }
			key = strings.trim_space(entry.content[:colon])
			value = strings.trim_space(entry.content[colon + 1:])
		}
		if key == "" { return .Empty_Key, entry.number }
		for existing in node.keys {
			if existing == key { return .Duplicate_Key, entry.number }
		}
		index^ += 1
		child := Yaml_Node{line = entry.number}
		if value == "" {
			if index^ >= len(lines) || lines[index^].indent <= indent { return .Missing_Value, entry.number }
			child.kind = .Map
			child.keys = make([dynamic]string, allocator)
			child.children = make([dynamic]Yaml_Node, allocator)
			error, line := yaml_parse_map(lines, index, lines[index^].indent, &child, allocator)
			if error != .None { destroy_yaml(&child); return error, line }
		} else if value[0] == '[' {
			if value[len(value) - 1] != ']' { return .Bad_List, entry.number }
			child.kind = .List
			child.children = make([dynamic]Yaml_Node, allocator)
			inner := strings.trim_space(value[1:len(value) - 1])
			for inner != "" {
				comma := strings.index_byte(inner, ',')
				item := inner
				if comma >= 0 { item, inner = inner[:comma], inner[comma + 1:] } else { inner = "" }
				item = strings.trim_space(item)
				scalar, ok := yaml_scalar(item, entry.number)
				if !ok || item == "" || item[0] == '[' { destroy_yaml(&child); return .Bad_List, entry.number }
				append(&child.children, scalar)
				if comma >= 0 && strings.trim_space(inner) == "" { destroy_yaml(&child); return .Bad_List, entry.number }
			}
		} else {
			scalar, ok := yaml_scalar(value, entry.number)
			if !ok { return .Bad_Quote, entry.number }
			child = scalar
		}
		append(&node.keys, key)
		append(&node.children, child)
	}
	return .None, 0
}

@(private = "file")
yaml_scalar :: proc(text: string, line: int) -> (Yaml_Node, bool) {
	node := Yaml_Node{kind = .Scalar, text = text, line = line}
	if len(text) > 0 && text[0] == '"' {
		if len(text) < 2 || text[len(text) - 1] != '"' { return {}, false }
		inner := text[1:len(text) - 1]
		// No escapes: a backslash or an inner quote is an error, not a guess.
		if strings.index_byte(inner, '"') >= 0 || strings.index_byte(inner, '\\') >= 0 { return {}, false }
		node.text, node.quoted = inner, true
	}
	return node, true
}

// yaml_get finds a key of a map node.
yaml_get :: proc(node: ^Yaml_Node, key: string) -> (^Yaml_Node, bool) {
	if node == nil || node.kind != .Map { return nil, false }
	for existing, i in node.keys {
		if existing == key { return &node.children[i], true }
	}
	return nil, false
}

yaml_error_text :: proc(error: Yaml_Error) -> string {
	switch error {
	case .None: return "no error"
	case .Tab_Indent: return "tab in indentation (use spaces)"
	case .Bad_Indent: return "unexpected indentation"
	case .Missing_Colon: return "expected `key: value`"
	case .Empty_Key: return "empty key"
	case .Duplicate_Key: return "key repeated in the same map"
	case .Missing_Value: return "key has no value and no indented block"
	case .Bad_Quote: return "unbalanced or escaped double quote"
	case .Bad_List: return "malformed inline list (expected [a, b, c])"
	case .Unsupported: return "YAML feature outside the supported subset"
	}
	return "unknown error"
}

// Config_Reader collects the warnings of one config file's reading.
Config_Reader :: struct {
	file:     string,
	warnings: [dynamic]string,
}

destroy_config_reader :: proc(reader: ^Config_Reader) {
	for warning in reader.warnings { delete(warning) }
	delete(reader.warnings)
	reader.warnings = nil
}

config_warn :: proc(reader: ^Config_Reader, line: int, format: string, args: ..any) {
	message := fmt.tprintf(format, ..args)
	append(&reader.warnings, fmt.aprintf("%s:%d: %s", reader.file, line, message))
}

// config_keys warns about every key of a map that is not in `allowed`: a typo
// in a tuning file otherwise changes nothing, silently.
config_keys :: proc(reader: ^Config_Reader, node: ^Yaml_Node, allowed: []string) {
	if node == nil || node.kind != .Map { return }
	for key, i in node.keys {
		known := false
		for name in allowed { if name == key { known = true; break } }
		if !known { config_warn(reader, node.children[i].line, "unknown key `%s` ignored", key) }
	}
}

// config_scalar is a present key's scalar, warning when it is a list or map.
config_scalar :: proc(reader: ^Config_Reader, node: ^Yaml_Node, key: string) -> (^Yaml_Node, bool) {
	value, found := yaml_get(node, key)
	if !found { return nil, false }
	if value.kind != .Scalar {
		config_warn(reader, value.line, "`%s` expects a single value; keeping the default", key)
		return nil, false
	}
	return value, true
}

// config_is_word: the key is present and holds this word (from_cif, ...).
config_is_word :: proc(node: ^Yaml_Node, key, word: string) -> bool {
	value, found := yaml_get(node, key)
	return found && value.kind == .Scalar && value.text == word
}

// Each getter reports whether it took the file's value.
config_float :: proc(reader: ^Config_Reader, node: ^Yaml_Node, key: string, field: ^f64, low, high: f64) -> bool {
	value := config_scalar(reader, node, key) or_return
	number, ok := strconv.parse_f64(value.text)
	if !ok || number < low || number > high {
		config_warn(reader, value.line, "`%s: %s` is not a number from %v to %v; keeping %v", key, value.text, low, high, field^)
		return false
	}
	field^ = number
	return true
}

config_int :: proc(reader: ^Config_Reader, node: ^Yaml_Node, key: string, field: ^int, low, high: int) -> bool {
	value := config_scalar(reader, node, key) or_return
	number, ok := strconv.parse_int(value.text, 10)
	if !ok || number < low || number > high {
		config_warn(reader, value.line, "`%s: %s` is not a whole number from %d to %d; keeping %d", key, value.text, low, high, field^)
		return false
	}
	field^ = number
	return true
}

config_bool :: proc(reader: ^Config_Reader, node: ^Yaml_Node, key: string, field: ^bool) -> bool {
	value := config_scalar(reader, node, key) or_return
	switch value.text {
	case "true": field^ = true
	case "false": field^ = false
	case:
		config_warn(reader, value.line, "`%s: %s` is not true or false; keeping %v", key, value.text, field^)
		return false
	}
	return true
}

config_string :: proc(reader: ^Config_Reader, node: ^Yaml_Node, key: string, field: ^string) -> bool {
	value := config_scalar(reader, node, key) or_return
	if value.text == "" {
		config_warn(reader, value.line, "`%s` is empty; keeping %q", key, field^)
		return false
	}
	field^ = value.text
	return true
}

// config_choice reads one of a fixed set of words into its index.
config_choice :: proc(reader: ^Config_Reader, node: ^Yaml_Node, key: string, field: ^int, choices: []string) -> bool {
	value := config_scalar(reader, node, key) or_return
	for choice, i in choices {
		if choice == value.text { field^ = i; return true }
	}
	config_warn(reader, value.line, "`%s: %s` is not one of %v; keeping %s", key, value.text, choices, choices[field^] if field^ >= 0 && field^ < len(choices) else "?")
	return false
}

// config_int_list reads an inline list of whole numbers, all within low..high,
// with min_count..len(out) items. A bad list leaves out and count untouched and
// returns false; so does a missing key, without a warning.
config_int_list :: proc(reader: ^Config_Reader, node: ^Yaml_Node, key: string, out: []int, count: ^int, low, high, min_count: int) -> bool {
	value, found := yaml_get(node, key)
	if !found { return false }
	parsed: [64]int
	limit := min(len(out), len(parsed))
	if value.kind != .List || len(value.children) < min_count || len(value.children) > limit {
		config_warn(reader, value.line, "`%s` expects a list [a, b, ...] of %d to %d whole numbers; keeping the default", key, min_count, limit)
		return false
	}
	for item, i in value.children {
		number, ok := strconv.parse_int(item.text, 10)
		if !ok || number < low || number > high {
			config_warn(reader, value.line, "`%s` item %d (%s) is not a whole number from %d to %d; keeping the default", key, i, item.text, low, high)
			return false
		}
		parsed[i] = number
	}
	// The unused tail is cleared, so equal lists compare equal.
	for &slot in out { slot = 0 }
	copy(out, parsed[:len(value.children)])
	count^ = len(value.children)
	return true
}
