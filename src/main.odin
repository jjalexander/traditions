package main

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"
import "traditions:cultures"

USAGE :: "Usage: traditions --game PATH_TO_ORIGINAL_INSTALLATION [--check] [--export-combat-config OUT.yaml] [--smoke-test map|sprites|gui|menus|game] [--map-center X,Y] [--map-zoom Z] [--gui-screen NAME] [--gui-pointer X,Y] [--gui-state 0-4] [--campaign-segment N] [--scenario-row N] [--gui-all-screens] [--vsync] [--api PORT] [--truce-soldiers N] [--texture-probe MINUTES] [--autoplay MAP --minutes N [--seed S] [--ai noop|refuse|script] [--out FILE.csv] [--expect REF.csv] [--expect-hash H] [--trace-sites] [--capture-farms DIR] [--capture-battles DIR] [--capture-roads DIR] [--trace-fish DIR] [--watch X,Y,R [--watch-dir DIR]]]"

usage :: proc() {
	fmt.eprintln("Cultures (2000) is required to run this engine.")
	fmt.eprintln(USAGE)
}

parse_map_center :: proc(text: string, focus: ^cultures.Map_Focus) -> bool {
	comma := strings.index_byte(text, ',')
	if comma <= 0 || comma + 1 >= len(text) { return false }
	x, x_ok := strconv.parse_int(text[:comma])
	y, y_ok := strconv.parse_int(text[comma + 1:])
	if !x_ok || !y_ok { return false }
	focus.world = cultures.Terrain_Point{x = x, y = y}
	focus.has = true
	return true
}

parse_gui_pointer :: proc(text: string, gui_focus: ^cultures.Gui_Focus) -> bool {
	comma := strings.index_byte(text, ',')
	if comma <= 0 || comma + 1 >= len(text) { return false }
	x, x_ok := strconv.parse_f32(text[:comma])
	y, y_ok := strconv.parse_f32(text[comma + 1:])
	if !x_ok || !y_ok { return false }
	gui_focus.has_pointer = true
	gui_focus.pointer = {x, y}
	return true
}

main :: proc() {
	game := ""
	check := false
	export_combat := ""
	smoke :=cultures.Viewer_Smoke_Mode.None
	focus := cultures.Map_Focus{}
	gui_focus := cultures.Gui_Focus{forced_state = -1, campaign_segment = -1, scenario_row = -1}
	autoplay := cultures.Autoplay_Options{minutes = 30}
	api_port := 0
	texture_probe := 0

	args := os.args[1:]
	index := 0
	for index < len(args) {
		argument := args[index]
		switch argument {
		case "--game":
			index += 1
			if index >= len(args) { usage(); os.exit(2) }
			game = args[index]
		case "--check":
			check = true
		case "--export-combat-config":
			index += 1
			if index >= len(args) || args[index] == "" {
				fmt.eprintln("--export-combat-config expects the output .yaml path")
				os.exit(2)
			}
			export_combat = args[index]
		case "--smoke-test":
			index += 1
			if index >= len(args) { usage(); os.exit(2) }
			switch args[index] {
			case "map": smoke = .Map
			case "sprites": smoke = .Sprites
			case "gui": smoke = .GUI
			case "menus": smoke = .Menus
			case "game": smoke = .Game
			case:
				fmt.eprintln("--smoke-test expects map, sprites, gui, menus, or game")
				os.exit(2)
			}
		case "--map-center":
			index += 1
			if index >= len(args) || !parse_map_center(args[index], &focus) {
				fmt.eprintln("--map-center expects X,Y in terrain world coordinates")
				os.exit(2)
			}
		case "--gui-screen":
			index += 1
			if index >= len(args) || args[index] == "" {
				fmt.eprintln("--gui-screen expects part of a GUI screen name")
				os.exit(2)
			}
			gui_focus.screen = args[index]
		case "--gui-pointer":
			index += 1
			if index >= len(args) || !parse_gui_pointer(args[index], &gui_focus) {
				fmt.eprintln("--gui-pointer expects X,Y viewport coordinates")
				os.exit(2)
			}
		case "--gui-state":
			index += 1
			if index >= len(args) {
				fmt.eprintln("--gui-state expects the artwork state 0 to 4")
				os.exit(2)
			}
			state, state_ok := strconv.parse_int(args[index])
			if !state_ok || state < 0 || state > 4 {
				fmt.eprintln("--gui-state expects the artwork state 0 to 4")
				os.exit(2)
			}
			gui_focus.forced_state = state
		case "--gui-all-screens":
			gui_focus.all_screens = true
		case "--vsync":
			cultures.render_vsync_enabled = true
		case "--autoplay":
			index += 1
			if index >= len(args) || args[index] == "" {
				fmt.eprintln("--autoplay expects a map path, as data_m/f_010.map")
				os.exit(2)
			}
			autoplay.map_path = args[index]
		case "--minutes":
			index += 1
			minutes, minutes_ok := 0, false
			if index < len(args) { minutes, minutes_ok = strconv.parse_int(args[index]) }
			if !minutes_ok || minutes < 1 || minutes > 100000 {
				fmt.eprintln("--minutes expects a number of game minutes from 1")
				os.exit(2)
			}
			autoplay.minutes = minutes
		case "--texture-probe":
			index += 1
			minutes, minutes_ok := 0, false
			if index < len(args) { minutes, minutes_ok = strconv.parse_int(args[index]) }
			if !minutes_ok || minutes < 1 || minutes > 100000 {
				fmt.eprintln("--texture-probe expects a number of game minutes from 1")
				os.exit(2)
			}
			texture_probe = minutes
		case "--seed":
			index += 1
			seed, seed_ok := u64(0), false
			if index < len(args) { seed, seed_ok = strconv.parse_u64(args[index]) }
			if !seed_ok {
				fmt.eprintln("--seed expects a non-negative number")
				os.exit(2)
			}
			autoplay.seed = u32(seed)
		case "--out":
			index += 1
			if index >= len(args) || args[index] == "" {
				fmt.eprintln("--out expects the CSV path")
				os.exit(2)
			}
			autoplay.out = args[index]
		case "--ai":
			index += 1
			if index >= len(args) || args[index] == "" {
				fmt.eprintln("--ai expects a computer player: noop, refuse, script, script:PATH or script+NAME=VALUE")
				os.exit(2)
			}
			autoplay.ai = args[index]
		case "--expect":
			index += 1
			if index >= len(args) || args[index] == "" {
				fmt.eprintln("--expect expects a reference CSV path")
				os.exit(2)
			}
			autoplay.expect = args[index]
		case "--trace-sites":
			autoplay.trace_sites = true
		case "--watch":
			index += 1
			parts := index < len(args) ? strings.split(args[index], ",", context.temp_allocator) : nil
			ok := len(parts) == 3
			for part, i in parts {
				value, value_ok := strconv.parse_int(part)
				ok = ok && value_ok && value >= 0
				if i < 3 { autoplay.watch[i] = value }
			}
			if !ok {
				fmt.eprintln("--watch expects X,Y,R: a cell and a radius in cells")
				os.exit(2)
			}
			autoplay.has_watch = true
		case "--watch-dir":
			index += 1
			if index >= len(args) || args[index] == "" {
				fmt.eprintln("--watch-dir expects a folder for the pictures")
				os.exit(2)
			}
			autoplay.watch_dir = args[index]
		case "--capture-roads":
			index += 1
			if index >= len(args) || args[index] == "" {
				fmt.eprintln("--capture-roads expects a folder for the pictures")
				os.exit(2)
			}
			autoplay.capture_roads = args[index]
		case "--capture-farms":
			index += 1
			if index >= len(args) || args[index] == "" {
				fmt.eprintln("--capture-farms expects a folder for the pictures")
				os.exit(2)
			}
			autoplay.capture_farms = args[index]
		case "--capture-battles":
			index += 1
			if index >= len(args) || args[index] == "" {
				fmt.eprintln("--capture-battles expects a folder for the pictures")
				os.exit(2)
			}
			autoplay.capture_battles = args[index]
		case "--api":
			index += 1
			port, port_ok := u64(0), false
			if index < len(args) { port, port_ok = strconv.parse_u64(args[index]) }
			if !port_ok || port == 0 || port > 65535 {
				fmt.eprintln("--api expects a port from 1 to 65535")
				os.exit(2)
			}
			api_port = int(port)
			autoplay.api_port = api_port
		case "--truce-soldiers":
			index += 1
			truce, truce_ok := u64(0), false
			if index < len(args) { truce, truce_ok = strconv.parse_u64(args[index]) }
			if !truce_ok || truce == 0 || truce > 100000 {
				fmt.eprintln("--truce-soldiers expects a soldier count from 1 to 100000")
				os.exit(2)
			}
			autoplay.truce_soldiers = int(truce)
		case "--trace-fish":
			index += 1
			if index >= len(args) || args[index] == "" {
				fmt.eprintln("--trace-fish expects a folder for the pictures")
				os.exit(2)
			}
			autoplay.trace_fish = args[index]
		case "--expect-hash":
			index += 1
			hash, hash_ok := u64(0), false
			if index < len(args) { hash, hash_ok = strconv.parse_u64_of_base(args[index], 16) }
			if !hash_ok {
				fmt.eprintln("--expect-hash expects the csv_hash a run printed (16 hex digits)")
				os.exit(2)
			}
			autoplay.expect_hash, autoplay.has_hash = hash, true
		case "--campaign-segment":
			index += 1
			if index >= len(args) {
				fmt.eprintln("--campaign-segment expects the declared segment index")
				os.exit(2)
			}
			segment, segment_ok := strconv.parse_int(args[index])
			if !segment_ok || segment < 0 || segment > 64 {
				fmt.eprintln("--campaign-segment expects a segment index from 0 to 64")
				os.exit(2)
			}
			gui_focus.campaign_segment = segment
		case "--scenario-row":
			index += 1
			if index >= len(args) {
				fmt.eprintln("--scenario-row expects a row index")
				os.exit(2)
			}
			row, row_ok := strconv.parse_int(args[index])
			if !row_ok || row < 0 || row > 4096 {
				fmt.eprintln("--scenario-row expects a row index from 0 to 4096")
				os.exit(2)
			}
			gui_focus.scenario_row = row
		case "--map-zoom":
			index += 1
			if index >= len(args) {
				fmt.eprintln("--map-zoom expects a positive number")
				os.exit(2)
			}
			zoom, zoom_ok := strconv.parse_f32(args[index])
			if !zoom_ok || zoom <= 0 || zoom > 8 {
				fmt.eprintln("--map-zoom expects a number between 0 and 8")
				os.exit(2)
			}
			focus.zoom = zoom
		case:
			usage()
			os.exit(2)
		}
		index += 1
	}

	if game == "" { usage(); os.exit(2) }

	installation, installation_error := cultures.validate_installation(game)
	if installation_error != .None {
		fmt.eprintfln("%s", cultures.installation_error_message(installation_error))
		fmt.eprintfln("Supplied path: %s", game)
		os.exit(1)
	}
	defer cultures.destroy_installation(&installation)

	if export_combat != "" {
		if !cultures.export_combat_config(&installation, export_combat) { os.exit(1) }
		return
	}

	if check {
		_, ok := cultures.check_corpus(&installation)
		if !ok {
			fmt.eprintln("Corpus check found corrupt supported assets; see diagnostics above.")
			os.exit(1)
		}
		fmt.printfln("Validated Cultures installation: %s", installation.root)
		return
	}

	if texture_probe > 0 {
		if !cultures.run_texture_probe(&installation, texture_probe) { os.exit(1) }
		return
	}

	if autoplay.map_path != "" {
		ok, mismatch := cultures.run_autoplay(&installation, autoplay)
		if !ok { os.exit(1) }
		// The metrics differ from --expect or --expect-hash.
		if mismatch { os.exit(3) }
		return
	}

	cultures.run_viewer(&installation, smoke, focus, gui_focus, api_port, autoplay.truce_soldiers)
}
