package cultures

Gui_Error :: enum {
	None,
	Invalid_Definition,
	Unknown_Section,
	Unknown_Field,
	Invalid_Name,
	Duplicate_Name,
	Invalid_Singleton,
	Invalid_Field,
	Invalid_Resolution,
	Invalid_Geometry,
	Missing_Layout_Part,
	Invalid_Layout_Part,
	Unknown_Layout,
	Unknown_Style,
	Missing_Asset,
	Sprite_Out_Of_Bounds,
	Dimension_Mismatch,
}

LAYOUT_PART_NAMES :: [9]string{
	"BOB_UP_LEFT", "BOB_UP_CENTER", "BOB_UP_RIGHT",
	"BOB_MIDDLE_LEFT", "BOB_MIDDLE_CENTER", "BOB_MIDDLE_RIGHT",
	"BOB_DOWN_LEFT", "BOB_DOWN_CENTER", "BOB_DOWN_RIGHT",
}

Layout_Part :: struct {
	key:        string,
	args:       []string,
	has_sprite: bool,
	library:    string,
	sprite:     int,
	width:      int,
	height:     int,
	has_extra:  bool,
	extra:      int,
}

Gui_Layout :: struct {
	name:  string,
	font:  string,
	parts: [9]Layout_Part,
}

Gui :: struct {
	definition:        Definition,
	layout_definition: Definition,
	layouts:           [dynamic]Gui_Layout,
}

gui_layout_has_background :: proc(layout: ^Gui_Layout) -> bool {
	for part in layout.parts {
		if part.has_sprite { return true }
	}
	return false
}

// A sprite-less BOB_UP_LEFT part can carry the original common text-origin
// inset. Headline uses 8; layouts without the scalar use the control's top.
gui_layout_text_inset :: proc(layout: ^Gui_Layout) -> int {
	if layout == nil { return 0 }
	part := &layout.parts[0]
	if part.has_sprite || len(part.args) != 1 { return 0 }
	value, valid := definition_integer(part.args[0])
	if !valid { return 0 }
	return value
}

gui_layout_tile_axes :: proc(part_index: int) -> (horizontal, vertical: bool) {
	if part_index < 0 || part_index >= len(LAYOUT_PART_NAMES) { return false, false }
	return part_index % 3 == 1, part_index / 3 == 1
}

gui_char_slot :: proc(value: u8) -> int {
	if value < 32 { return -1 }
	return int(value) - 32
}

gui_palette_pixel :: proc(palette: ^[256]Rgb, value: u8) -> (Rgb, bool) {
	if value == 0 { return Rgb{}, false }
	return palette[value], true
}

gui_palette_remap :: proc(source, destination: ^[256]Rgb) -> [256]u8 {
	// Executable 0x44760e constructs this table over all 256 source entries.
	// Routine 0x483a30 compares PCX RGB palettes with the original weighted
	// squared distance. Equal scores retain the first destination index.
	//
	// This is the 8-bit destination-surface conversion: 0x44760e builds it from
	// the style's retained palette against the active display palette
	// (0x463929/0x4bdd18), and 0x485360 stores the composed index straight into
	// an 8-bit buffer. The 16-bit/32-bit drawers instead resolve the composed
	// index through the drawing palette's own 256-colour table, which keeps the
	// authored colour (see upload_palette_pixels).
	result: [256]u8
	for source_color, source_index in source {
		best_score := i64(0x7fffffffffffffff)
		best_index := 0
		for destination_color, destination_index in destination {
			dr := i64(int(source_color.r) - int(destination_color.r))
			dg := i64(int(source_color.g) - int(destination_color.g))
			db := i64(int(source_color.b) - int(destination_color.b))
			score := (15 * dr) * (15 * dr) + (65 * dg) * (65 * dg) + (29 * db) * (29 * db)
			if score >= best_score { continue }
			best_score = score
			best_index = destination_index
			if score == 0 { break }
		}
		result[source_index] = u8(best_index)
	}
	return result
}

gui_remapped_palette_pixel :: proc(remap: ^[256]u8, palette: ^[256]Rgb, value: u8) -> (Rgb, bool) {
	if value == 0 { return Rgb{}, false }
	return palette[remap[value]], true
}

// The original font metrics special-case whitespace to glyph slot 0x49,
// rather than measuring the intentionally empty space slot or inventing an
// advance from the font's line height.
gui_text_glyph_slot :: proc(value: u8) -> int {
	if value == ' ' || value == '\t' { return 0x49 }
	return gui_char_slot(value)
}

gui_font_advance :: proc(widths: []int, value: u8) -> int {
	slot := gui_text_glyph_slot(value)
	if slot < 0 || slot >= len(widths) { return 0 }
	return widths[slot] + 1
}

gui_font_text_width :: proc(widths: []int, text: string) -> int {
	width := 1
	for i in 0 ..< len(text) { width += gui_font_advance(widths, text[i]) }
	return width
}

// Text outlines are four one-pixel passes around the normally positioned
// text, in the original routine's order. The final normal pass is separate.
gui_text_outline_offset :: proc(pass: int) -> (x, y: int, present: bool) {
	switch pass {
	case 0: return -1, 0, true
	case 1: return 0, -1, true
	case 2: return 1, 0, true
	case 3: return 0, 1, true
	}
	return 0, 0, false
}

// Both control families store an enable flag followed by a remap-set name,
// but GUI_BUTTON has an additional tooltip argument before those fields.
gui_text_outline_style :: proc(field: ^Definition_Field) -> (style: string, enabled: bool) {
	if field == nil { return "", false }
	flag_argument := 11
	switch field.key {
	case "GUI_FIELD", "GUI_FIELD_OVERLAY":
	case "GUI_BUTTON": flag_argument = 12
	case: return "", false
	}
	if len(field.args) <= flag_argument + 1 { return "", false }
	flag, valid := definition_integer(field.args[flag_argument])
	if !valid || flag == 0 || field.args[flag_argument + 1] == "" { return "", false }
	return field.args[flag_argument + 1], true
}

Gui_Viking_Sequence :: struct {
	kind: int,
	library: string,
	palette: string,
	first, last: int,
	static_library_sprite: int,
}

// GUI_ANIMATION types are compiled into the original menu code, not emitted
// as GUI_ANIMATION records in gui.cif. BOBMANAGER_EXTRA and the corresponding
// palette-set declarations supply the resources used by these Viking states.
// Type 18 is the initial static Pause1 sprite in the common GUI library.
// The menu's static Viking composition places the bitmap bottom at the
// 800x600 viewport's bottom. The common drawer's hotspot is accounted for by
// its caller; it is not a replacement for the bitmap height here.
gui_viking_bottom_origin :: proc(viewport_height, bitmap_height: int) -> int {
	return viewport_height - bitmap_height
}

gui_viking_sequence :: proc(kind: int) -> (Gui_Viking_Sequence, bool) {
	switch kind {
	case 11: return Gui_Viking_Sequence{11, "GUI\\Graphics\\GUI_Viking_Bend_Forward_packed.bmd", "Animation Viking_Bend_Forward", 1, 70, -1}, true
	case 12: return Gui_Viking_Sequence{12, "GUI\\Graphics\\GUI_Viking_Eye_Look_packed.bmd", "Animation Viking_Eye_Blink", 1, 4, -1}, true
	case 13: return Gui_Viking_Sequence{13, "GUI\\Graphics\\GUI_Viking_Eye_Look_packed.bmd", "Animation Viking_Look_Back", 1, 24, -1}, true
	case 14: return Gui_Viking_Sequence{14, "GUI\\Graphics\\GUI_Viking_Nose_packed.bmd", "Animation Viking_Nose_Hit", 1, 21, -1}, true
	case 15: return Gui_Viking_Sequence{15, "GUI\\Graphics\\GUI_Viking_Nose_packed.bmd", "Animation Viking_Nose_Push", 1, 13, -1}, true
	case 16: return Gui_Viking_Sequence{16, "GUI\\Graphics\\GUI_Viking_Pause1_packed.bmd", "Animation Viking_Pause1", 1, 60, -1}, true
	case 17: return Gui_Viking_Sequence{17, "GUI\\Graphics\\GUI_Viking_Eye_Look_packed.bmd", "Animation Viking_Hola", 1, 27, -1}, true
	case 18: return Gui_Viking_Sequence{18, "GUI\\Graphics\\gui_rahmen_packed.bmd", "Animation Viking_Pause1", 460, 460, 460}, true
	}
	return Gui_Viking_Sequence{}, false
}

gui_next_viking_sequence :: proc(kind: int) -> int {
	// Inspection order, not an assertion about original input/event routing.
	order := []int{18, 16, 12, 13, 14, 15, 11, 17}
	for value, i in order {
		if value == kind { return order[(i + 1) % len(order)] }
	}
	return 18
}

// Buttons carry a command ID before their text ID; plain fields and inputs do
// not. Bitmap-button IDs elsewhere are tooltips, not labels drawn in the control.
gui_display_text_id :: proc(field: ^Definition_Field) -> (id: int, present: bool) {
	if field == nil { return 0, false }
	text_argument := 9
	switch field.key {
	case "GUI_FIELD", "GUI_FIELD_OVERLAY", "GUI_INPUT":
	case "GUI_BUTTON":
		text_argument = 10
	case:
		return 0, false
	}
	if len(field.args) <= text_argument { return 0, false }
	value, valid := definition_integer(field.args[text_argument])
	if !valid || value < 0 || value == 65535 { return 0, false }
	return value, true
}

gui_default_language_path :: proc(gui: ^Gui) -> (string, bool) {
	if gui == nil { return "", false }
	for &section in gui.definition.sections {
		if section.kind != "TEXTMANAGER" { continue }
		for field in section.fields {
			if field.key != "TEXTMANAGER" || len(field.args) != 2 { continue }
			id, valid := definition_integer(field.args[1])
			if valid && id == 0 { return field.args[0], true }
		}
	}
	return "", false
}

// Bitmap-button controls list five sprite indices after their text/tooltip
// IDs. The installed `MP Network Screen` names sprites 7, 8, 9, 8, 7 for
// `MainMenu Multi`, and sprite 8 is the coloured figure artwork that the
// reference capture shows while sprite 7 is the plain stone ornament. The
// first index is therefore the ordinary state and the following indices are
// the pointer-driven variants. Only the artwork selection is established;
// which palette record belongs to each state is not.
GUI_BITMAP_STATE_COUNT :: 5
GUI_BITMAP_SPRITE_ARGUMENT :: 10

gui_bitmap_button_sprite :: proc(field: ^Definition_Field, state: int) -> (int, bool) {
	if field == nil { return 0, false }
	if field.key != "GUI_BITMAPBUTTON" && field.key != "GUI_BITMAPBUTTON_O" { return 0, false }
	if state < 0 || state >= GUI_BITMAP_STATE_COUNT { return 0, false }
	at := GUI_BITMAP_SPRITE_ARGUMENT + state
	if at >= len(field.args) { return 0, false }
	return definition_integer(field.args[at])
}

// Pointer hover only selects the control's declared hover artwork. A forced
// inspection state takes precedence, and a disabled pointer (negative
// coordinates) keeps deterministic captures on the normal state.
// gui_control_state_for_pointer selects the ordinary, hover or pressed artwork.
// Bitmap buttons declare five sprite ids whose installed pattern is symmetric
// (for example 7, 8, 9, 8, 7), which fixes the order ordinary, hover, pressed
// followed by the two return states. `forced` keeps the inspection key and the
// deterministic captures working; `pressed` is the held pointer button.
gui_control_state_for_pointer :: proc(x, y, width, height, pointer_x, pointer_y: f32, forced: int, pressed := false) -> int {
	if forced > 0 { return forced }
	if width <= 0 || height <= 0 { return 0 }
	if pointer_x >= x && pointer_x < x + width && pointer_y >= y && pointer_y < y + height { return pressed ? 2 : 1 }
	return 0
}

gui_bitmap_state_name :: proc(state: int) -> string {
	switch state {
	case 0: return "normal"
	case 1: return "hover"
	case 2: return "pressed"
	}
	return "repeat"
}

// A small number of custom fields are compiled *hotspots* whose artwork is the
// animated mouse cursor rather than a menu graphic. The executable maps the
// resource name `MoorH` to `data_l\MouseMH.cur` in its cursor switch at
// 0x473577 and copies the resolved figure into that cursor object at
// 0x4701f3-0x47023b. Every available original menu capture leaves the declared
// 92x81 region at 650,0 showing only the background, so the viewer keeps the
// region (it still participates in pointer hover) but does not paint the
// figure over the menu.
GUI_CURSOR_HOTSPOT_NAMES := [1]string{"MoorH"}

gui_control_is_cursor_hotspot :: proc(field: ^Definition_Field) -> bool {
	if field == nil || len(field.args) == 0 { return false }
	if field.key != "GUI_FIELD_CUSTOM" && field.key != "GUI_FIELD_CUSTOM_O" { return false }
	for name in GUI_CURSOR_HOTSPOT_NAMES {
		if entry_name_equal(field.args[0], name) { return true }
	}
	return false
}

is_gui_control :: proc(key: string) -> bool {
	switch key {
	case "GUI_FIELD_CUSTOM", "GUI_FIELD", "GUI_BUTTON", "GUI_BITMAPBUTTON_O",
	     "GUI_FIELD_CUSTOM_O", "GUI_FIELD_OVERLAY", "GUI_BITMAPBUTTON", "GUI_LISTBOX",
	     "GUI_PALETTEBUTTON", "GUI_BUTTON_CUSTOM", "GUI_SLIDER", "GUI_INPUT":
		return true
	}
	return false
}

gui_section_kind :: proc(kind: string) -> bool {
	switch kind {
	case "REMAPTABLESET", "PALETTESET", "TEXTMANAGER", "BOBMANAGER", "SOUNDSET", "GUI_SCREEN":
		return true
	}
	return false
}

gui_field_allowed :: proc(kind, key: string) -> bool {
	switch kind {
	case "REMAPTABLESET":
		return key == "NAME" || key == "REMAPTABLE"
	case "PALETTESET":
		return key == "NAME" || key == "PALETTE"
	case "TEXTMANAGER":
		return key == "TEXTMANAGER"
	case "BOBMANAGER":
		return key == "BOBMANAGER" || key == "BOBMANAGER_EXTRA"
	case "SOUNDSET":
		return key == "NAME" || key == "SOUND"
	case "GUI_SCREEN":
		return key == "NAME" || key == "BACKGROUND" || key == "RESOLUTION" || is_gui_control(key)
	case "GUI_LAYOUT":
		if key == "NAME" || key == "FONT" {
			return true
		}
		for part in LAYOUT_PART_NAMES {
			if key == part {
				return true
			}
		}
	}
	return false
}

is_named_gui_section :: proc(kind: string) -> bool {
	return kind == "REMAPTABLESET" || kind == "PALETTESET" || kind == "SOUNDSET" || kind == "GUI_SCREEN"
}

field_occurrences :: proc(section: ^Definition_Section, key: string) -> int {
	count := 0
	for field in section.fields {
		if field.key == key {
			count += 1
		}
	}
	return count
}

unique_gui_names :: proc(definition: ^Definition) -> Gui_Error {
	for &section, section_index in definition.sections {
		if !is_named_gui_section(section.kind) && section.kind != "GUI_LAYOUT" {
			continue
		}
		name, ok := section_name(&section)
		if !ok {
			return .Invalid_Name
		}
		for &other, other_index in definition.sections {
			if other_index == section_index || other.kind != section.kind {
				continue
			}
			other_name, other_ok := section_name(&other)
			if !other_ok {
				return .Invalid_Name
			}
			if name == other_name {
				return .Duplicate_Name
			}
		}
	}
	return .None
}

validate_gui_screen :: proc(section: ^Definition_Section) -> Gui_Error {
	resolution_count := 0
	background_count := 0
	for field in section.fields {
		switch field.key {
		case "RESOLUTION":
			resolution_count += 1
			if len(field.args) != 2 {
				return .Invalid_Resolution
			}
			width, width_ok := definition_integer(field.args[0])
			height, height_ok := definition_integer(field.args[1])
			if !width_ok || !height_ok || width <= 0 || height <= 0 {
				return .Invalid_Resolution
			}
		case "BACKGROUND":
			background_count += 1
		case:
			if !is_gui_control(field.key) {
				continue
			}
			coordinate_at := 2
			if field.key == "GUI_SLIDER" {
				coordinate_at = 1
			}
			if len(field.args) < coordinate_at + 6 {
				return .Invalid_Geometry
			}
			for i in coordinate_at ..< coordinate_at + 4 {
				_, ok := definition_integer(field.args[i])
				if !ok {
					return .Invalid_Geometry
				}
			}
		}
	}
	if resolution_count != 1 || background_count > 1 {
		return .Invalid_Resolution
	}
	return .None
}

gui_style_exists :: proc(definition: ^Definition, name: string) -> bool {
	for &section in definition.sections {
		if section.kind != "REMAPTABLESET" && section.kind != "PALETTESET" {
			continue
		}
		section_name_value, ok := section_name(&section)
		if ok && section_name_value == name {
			return true
		}
	}
	return false
}

gui_layout_exists :: proc(layouts: []Gui_Layout, name: string) -> bool {
	for layout in layouts {
		if layout.name == name {
			return true
		}
	}
	return false
}

validate_gui_references :: proc(gui: ^Gui) -> Gui_Error {
	for &section in gui.definition.sections {
		if section.kind != "GUI_SCREEN" {
			continue
		}
		for &field in section.fields {
			if !is_gui_control(field.key) {
				continue
			}
			remap_at := 6
			if field.key == "GUI_SLIDER" {
				remap_at = 5
			} else if !gui_layout_exists(gui.layouts[:], field.args[1]) {
				return .Unknown_Layout
			}
			for i in remap_at ..< remap_at + 2 {
				if !gui_style_exists(&gui.definition, field.args[i]) {
					return .Unknown_Style
				}
			}
			if outline, enabled := gui_text_outline_style(&field); enabled && !gui_style_exists(&gui.definition, outline) {
				return .Unknown_Style
			}
		}
	}
	return .None
}

build_gui_layout :: proc(section: ^Definition_Section) -> (Gui_Layout, Gui_Error) {
	layout: Gui_Layout
	name, ok := section_name(section)
	if !ok {
		return layout, .Invalid_Name
	}
	layout.name = name
	font_count := 0
	for field in section.fields {
		if field.key != "FONT" {
			continue
		}
		font_count += 1
		if len(field.args) == 1 {
			layout.font = field.args[0]
		}
	}
	if font_count != 1 || layout.font == "" {
		return layout, .Invalid_Field
	}
	for part_name, i in LAYOUT_PART_NAMES {
		occurrences := 0
		for field in section.fields {
			if field.key != part_name {
				continue
			}
			occurrences += 1
			part := Layout_Part{key = part_name, args = field.args[:], sprite = -1, width = -1, height = -1}
			layout.parts[i] = part
			if len(field.args) != 0 && len(field.args) != 1 && len(field.args) != 4 && len(field.args) != 5 {
				return layout, .Invalid_Layout_Part
			}
			if len(field.args) == 1 {
				_, valid := definition_integer(field.args[0])
				if !valid {
					return layout, .Invalid_Layout_Part
				}
			}
			if len(field.args) >= 4 {
				sprite, sprite_ok := definition_integer(field.args[1])
				width, width_ok := definition_integer(field.args[2])
				height, height_ok := definition_integer(field.args[3])
				if !sprite_ok || !width_ok || !height_ok || sprite < 0 || width <= 0 || height <= 0 {
					return layout, .Invalid_Layout_Part
				}
				layout.parts[i].has_sprite = true
				layout.parts[i].library = field.args[0]
				layout.parts[i].sprite = sprite
				layout.parts[i].width = width
				layout.parts[i].height = height
				if len(field.args) == 5 {
					extra, extra_ok := definition_integer(field.args[4])
					if !extra_ok {
						return layout, .Invalid_Layout_Part
					}
					layout.parts[i].has_extra = true
					layout.parts[i].extra = extra
				}
			}
		}
		if occurrences != 1 {
			return layout, .Missing_Layout_Part
		}
	}
	return layout, .None
}

parse_gui :: proc(gui_data, layout_data: []u8, allocator := context.allocator) -> (Gui, Gui_Error) {
	gui: Gui
	success := false
	defer if !success {
		destroy_gui(&gui)
	}
	definition, definition_error := parse_definition(gui_data, allocator)
	if definition_error != .None {
		return Gui{}, .Invalid_Definition
	}
	gui.definition = definition
	layout_definition, layout_error := parse_definition(layout_data, allocator)
	if layout_error != .None {
		return Gui{}, .Invalid_Definition
	}
	gui.layout_definition = layout_definition
	gui.layouts = make([dynamic]Gui_Layout, allocator)

	for &section in gui.definition.sections {
		if !gui_section_kind(section.kind) {
			return Gui{}, .Unknown_Section
		}
		for field in section.fields {
			if !gui_field_allowed(section.kind, field.key) {
				return Gui{}, .Unknown_Field
			}
		}
	}
	if error := unique_gui_names(&gui.definition); error != .None {
		return Gui{}, error
	}
	singletons := []string{"TEXTMANAGER", "BOBMANAGER", "SOUNDSET"}
	for singleton in singletons {
		if definition_has_kind(&gui.definition, singleton) != 1 {
			return Gui{}, .Invalid_Singleton
		}
	}
	for &section in gui.definition.sections {
		if section.kind == "REMAPTABLESET" || section.kind == "PALETTESET" {
			key := "REMAPTABLE"
			if section.kind == "PALETTESET" {
				key = "PALETTE"
			}
			for field in section.fields {
				if field.key == key && len(field.args) != 1 {
					return Gui{}, .Invalid_Field
				}
			}
		}
		if section.kind == "GUI_SCREEN" {
			if error := validate_gui_screen(&section); error != .None {
				return Gui{}, error
			}
		}
	}

	for &section in gui.layout_definition.sections {
		if section.kind != "GUI_LAYOUT" {
			return Gui{}, .Unknown_Section
		}
		for field in section.fields {
			if !gui_field_allowed(section.kind, field.key) {
				return Gui{}, .Unknown_Field
			}
		}
	}
	if error := unique_gui_names(&gui.layout_definition); error != .None {
		return Gui{}, error
	}
	for &section in gui.layout_definition.sections {
		layout, error := build_gui_layout(&section)
		if error != .None {
			return Gui{}, error
		}
		append(&gui.layouts, layout)
	}
	if error := validate_gui_references(&gui); error != .None {
		return Gui{}, error
	}
	success = true
	return gui, .None
}

Named_Bmd :: struct {
	name:    string,
	library: Bmd_File,
}

Named_Fnt :: struct {
	name: string,
	font: Fnt_File,
}

validate_layout_assets :: proc(layouts: []Gui_Layout, libraries: []Named_Bmd, fonts: []Named_Fnt) -> (int, Gui_Error) {
	checked := 0
	for layout in layouts {
		font_found := false
		for named in fonts {
			if entry_name_equal(named.name, layout.font) {
				font_found = true
				break
			}
		}
		if !font_found {
			return checked, .Missing_Asset
		}
		for part in layout.parts {
			if !part.has_sprite {
				continue
			}
			library: ^Bmd_File
			for &named in libraries {
				if entry_name_equal(named.name, part.library) {
					library = &named.library
					break
				}
			}
			if library == nil {
				return checked, .Missing_Asset
			}
			if part.sprite >= len(library.sprites) {
				return checked, .Sprite_Out_Of_Bounds
			}
			sprite := &library.sprites[part.sprite]
			if sprite.width != part.width || sprite.height > part.height {
				return checked, .Dimension_Mismatch
			}
			checked += 1
		}
	}
	return checked, .None
}

destroy_gui :: proc(gui: ^Gui) {
	delete(gui.layouts)
	destroy_definition(&gui.definition)
	destroy_definition(&gui.layout_definition)
	gui^ = Gui{}
}
