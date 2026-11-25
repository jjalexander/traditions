package cultures

import "core:testing"

@(test)
yaml_reads_nested_maps_scalars_lists_and_comments :: proc(t: ^testing.T) {
	text := `# a comment line
rules:
  divisor: 100   # trailing comment
  name: "two words # not a comment"
  frames: [8, 9, 10]

  empty_list: []
units:
  "indian soldier":
    attack: 60
`
	root, error, line := parse_yaml(text)
	defer destroy_yaml(&root)
	testing.expect_value(t, error, Yaml_Error.None)
	testing.expect_value(t, line, 0)
	testing.expect_value(t, len(root.keys), 2)
	rules, found := yaml_get(&root, "rules")
	testing.expect(t, found && rules.kind == .Map)
	divisor, _ := yaml_get(rules, "divisor")
	testing.expect_value(t, divisor.text, "100")
	testing.expect_value(t, divisor.line, 3)
	name, _ := yaml_get(rules, "name")
	testing.expect_value(t, name.text, "two words # not a comment")
	testing.expect(t, name.quoted)
	frames, _ := yaml_get(rules, "frames")
	testing.expect_value(t, frames.kind, Yaml_Kind.List)
	testing.expect_value(t, len(frames.children), 3)
	testing.expect_value(t, frames.children[2].text, "10")
	empty, _ := yaml_get(rules, "empty_list")
	testing.expect_value(t, len(empty.children), 0)
	units, _ := yaml_get(&root, "units")
	indian, indian_found := yaml_get(units, "indian soldier")
	testing.expect(t, indian_found)
	attack, _ := yaml_get(indian, "attack")
	testing.expect_value(t, attack.text, "60")
}

@(test)
yaml_rejects_what_it_does_not_support :: proc(t: ^testing.T) {
	cases := [?]struct {
		text:  string,
		error: Yaml_Error,
		line:  int,
	}{
		{"a:\n\tb: 1\n", .Tab_Indent, 2},
		{"a: 1\n  b: 2\n", .Bad_Indent, 2},
		{"a 1\n", .Missing_Colon, 1},
		{"a: 1\na: 2\n", .Duplicate_Key, 2},
		{"a:\nb: 1\n", .Missing_Value, 1},
		{"a: \"x\n", .Bad_Quote, 1},
		{"a: [1, 2\n", .Bad_List, 1},
		{"a: [1, , 2]\n", .Bad_List, 1},
		{"a:\n  - 1\n", .Unsupported, 2},
		{"  a: 1\n", .Bad_Indent, 1},
		{"a:\n    b: 1\n  c: 2\n", .Bad_Indent, 3},
	}
	for c in cases {
		root, error, line := parse_yaml(c.text)
		destroy_yaml(&root)
		testing.expectf(t, error == c.error && line == c.line, "%q: got %v line %d, want %v line %d", c.text, error, line, c.error, c.line)
	}
}

@(test)
config_getters_keep_defaults_on_missing_or_bad_values :: proc(t: ^testing.T) {
	text := "speed: 0.5\ncount: twelve\nflag: yes\nmode: fast\nlist: [1, 99]\ngood_list: [3, 4]\ntypo: 1\n"
	root, error, _ := parse_yaml(text)
	defer destroy_yaml(&root)
	testing.expect_value(t, error, Yaml_Error.None)
	reader := Config_Reader{file = "test.yaml"}
	defer destroy_config_reader(&reader)
	speed, count, missing := 1.0, 7, 3
	flag := true
	mode := 0
	list: [4]int
	list_count := 0
	config_float(&reader, &root, "speed", &speed, 0, 10)
	config_int(&reader, &root, "count", &count, 0, 100)
	config_int(&reader, &root, "missing", &missing, 0, 100)
	config_bool(&reader, &root, "flag", &flag)
	config_choice(&reader, &root, "mode", &mode, {"slow", "normal"})
	bad := config_int_list(&reader, &root, "list", list[:], &list_count, 0, 10, 1)
	good := config_int_list(&reader, &root, "good_list", list[:], &list_count, 0, 10, 1)
	config_keys(&reader, &root, {"speed", "count", "flag", "mode", "list", "good_list"})
	testing.expect_value(t, speed, 0.5)
	testing.expect_value(t, count, 7)
	testing.expect_value(t, missing, 3)
	testing.expect_value(t, flag, true)
	testing.expect_value(t, mode, 0)
	testing.expect(t, !bad && good)
	testing.expect_value(t, list_count, 2)
	testing.expect_value(t, list[1], 4)
	// count, flag, mode, list and the typo each warn once.
	testing.expect_value(t, len(reader.warnings), 5)
}
