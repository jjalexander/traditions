package main

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"
import "traditions:cultures"

USAGE :: "Usage: traditions --game PATH_TO_ORIGINAL_INSTALLATION [--check] [--smoke-test map|sprites|gui] [--map-center X,Y] [--map-zoom Z]"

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

main :: proc() {
	game := ""
	check := false
	smoke := cultures.Viewer_Smoke_Mode.None
	focus := cultures.Map_Focus{}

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
		case "--smoke-test":
			index += 1
			if index >= len(args) { usage(); os.exit(2) }
			switch args[index] {
			case "map": smoke = .Map
			case "sprites": smoke = .Sprites
			case "gui": smoke = .GUI
			case:
				fmt.eprintln("--smoke-test expects map, sprites, or gui")
				os.exit(2)
			}
		case "--map-center":
			index += 1
			if index >= len(args) || !parse_map_center(args[index], &focus) {
				fmt.eprintln("--map-center expects X,Y in terrain world coordinates")
				os.exit(2)
			}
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

	if check {
		_, ok := cultures.check_corpus(&installation)
		if !ok {
			fmt.eprintln("Corpus check found corrupt supported assets; see diagnostics above.")
			os.exit(1)
		}
		fmt.printfln("Validated Cultures installation: %s", installation.root)
		return
	}

	cultures.run_viewer(&installation, smoke, focus)
}
