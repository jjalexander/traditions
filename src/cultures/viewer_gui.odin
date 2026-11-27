package cultures

import "core:fmt"
import "core:math"
import "core:strings"
import rl "vendor:raylib"
import rlgl "vendor:raylib/rlgl"

Gui_Palette :: struct {
	path: string,
	colors: [256]Rgb,
	// Whether the style record came from REMAPTABLESET rather than PALETTESET.
	// Both kinds resolve pixels through this retained PCX palette; the flag only
	// keeps cache entries for the two declaration kinds distinct.
	has_remap: bool,
}

Gui_Background :: struct {
	path: string,
	texture: rl.Texture,
}

// A resolved preview path per row source, so the mission script is parsed once.
Gui_Preview_Path :: struct {
	source: string,
	path:   string,
}

// A per-map preview picture (`data_m\<map>.pcx`, 175x130) shown in the
// parchment panel's Map Pic rectangle.
Gui_Preview :: struct {
	path:    string,
	texture: rl.Texture,
}

Gui_Graphic :: struct {
	library: string,
	sprite: int,
	style: string,
	// Palette record chosen for the drawn state. Installed styles list one
	// record per state (Campaign: Campaign, Campaign_MouseOver,
	// Campaign_Pressed, Campaign, Campaign), so hover and pressed artwork
	// resolve through their own authored palette instead of the ordinary one.
	state: int,
	texture: rl.Texture,
	hotspot: Terrain_Point,
	width, height: int,
}

// One row of an installed map's text file (`data_m/*_txt.cif`): the scenario
// name, its tooltip/description and the source entry. Listboxes are filled at
// runtime by the original; these installed texts are the declared source for
// the strings they display.
Gui_Scenario_Row :: struct {
	name:        string,
	description: string,
	source:      string,
	// Rows declared by our own MVP content carry their map and preview directly;
	// rows read from the installation resolve them from the mission script.
	map_path:     string,
	preview_path: string,
	family:       Gui_Row_Family,
}

GUI_ANIMATION_FRAME_SECONDS :: ANIMATION_FRAME_SECONDS
// Window in which a second click on the same list row counts as a double-click.
GUI_DOUBLE_CLICK_SECONDS :: 0.45
GUI_SYSTEM_PALETTE_PATH :: "data/system/palette.pcx"
GUI_MENU_BACKGROUND_PATH :: "GUI\\Graphics\\Background.bmp"

// Gui_Focus makes GUI parity captures reproducible: a fixed pointer position
// enables per-control hover (smoke captures disable hover otherwise), a forced
// state selects one of the five artwork states, and a screen filter selects a
// single named screen instead of cycling every screen.
Gui_Focus :: struct {
	has_pointer:  bool,
	pointer:      rl.Vector2,
	forced_state: int,
	// Inspection-only campaign board segment; negative keeps the first declared
	// segment so captures and startup stay deterministic.
	campaign_segment: int,
	// Inspection-only scenario row; negative keeps the first row.
	scenario_row: int,
	// all_screens restores the full inspector instead of the focused menus.
	all_screens: bool,
	screen:       string,
}

Gui_View :: struct {
	gui: Gui,
	language: Language_Table,
	language_path: string,
	has_language: bool,
	// screens is the navigation set the viewer walks; all_screens keeps every
	// declared GUI screen so the inspector escape hatch can restore it. focused is
	// true while screens holds the focused menu set.
	screens: [dynamic]int,
	all_screens: [dynamic]int,
	focused: bool,
	selected: int,
	libraries: [dynamic]Named_Bmd,
	fonts: [dynamic]Named_Fnt,
	palettes: [dynamic]Gui_Palette,
	active_palette: [256]Rgb,
	has_active_palette: bool,
	backgrounds: [dynamic]Gui_Background,
	previews: [dynamic]Gui_Preview,
	preview_paths: [dynamic]Gui_Preview_Path,
	// Row filter of the screen being drawn, so the map preview resolves the same
	// selection the listbox does regardless of control order.
	filter: Gui_Row_Filter,
	// Focused menu flow: current screen history, the control the mouse went down
	// on, and the last ignored-action notice.
	menu_flow:         Menu_Flow,
	press_id:          int,
	press_screen:      string,
	menu_notice:       string,
	menu_notice_until: f64,
	// The row the listbox currently shows as selected (click or keyboard).
	listbox_selected: int,
	// Declared RESOLUTION of the screen being drawn; the game session renders at it.
	screen_width:  int,
	screen_height: int,
	// Set when the user asks to start the selected mission (Enter or clicking the
	// already-selected row); the viewer acts on it before the next frame.
	menu_start_requested: bool,
	// Double-click detection for the list: a second click on the same row within the
	// window starts the mission, a single click only selects it.
	last_click_row:  int,
	last_click_time: f64,
	// Diagnostic: when the last start request was made, to report load time.
	pending_start_timer: f64,
	// The open lobby (Viewer.lobby) drawn over the MP Lobby screen, and the row
	// filter of the list that opened it, so its map picture and name show the
	// row that was double-clicked.
	lobby:        ^Lobby,
	lobby_filter: Gui_Row_Filter,
	graphics: [dynamic]Gui_Graphic,
	error: Render_Error,
	unresolved: int,
	viking_kind: int,
	viking_frame: int,
	viking_next_frame: f64,
	// Bitmap-button artwork state. A forced value above zero overrides pointer
	// hover for inspection; zero means "normal unless the pointer is inside the
	// control", and pointer_enabled keeps deterministic captures normal.
	control_state: int,
	// Campaign board segment and scenario row selection are viewer inspection
	// state; the original derives both from campaign progress and map data.
	campaign_segment: int,
	campaign_button_count: int,
	scenarios: [dynamic]Gui_Scenario_Row,
	scenario_selected: int,
	// Geometry of the listbox drawn this frame, so the runtime tooltip field can
	// resolve which row the pointer is over.
	listbox_rect: rl.Rectangle,
	listbox_row_height: f32,
	listbox_first_offset: f32,
	listbox_rows: [dynamic]int,
	// Scrolling the list: the first row shown, how many rows fit, whether the next
	// frame scrolls to the selection (keyboard or flag), the scroll bar's track and
	// thumb length as drawn this frame, and whether the thumb is being dragged.
	listbox_first:    int,
	listbox_visible:  int,
	listbox_follow:   bool,
	listbox_track:    rl.Rectangle,
	listbox_thumb:    f32,
	listbox_dragging: bool,
	pointer_enabled: bool,
	pointer: rl.Vector2,
	pointer_down: bool,
	// A fixed pointer position (--gui-pointer) replaces the live mouse so GUI
	// hover captures are reproducible.
	pointer_fixed: bool,
	// The GUI is composed at its declared resolution and then blitted to the
	// window, matching the original 800x600 display path: fractional window
	// scales filter the finished screen instead of re-rasterising every glyph
	// and sprite edge.
	layer: rl.RenderTexture,
	layer_width: int,
	layer_height: int,
}

load_gui_view :: proc(assets: ^Render_Assets, allocator := context.allocator) -> Gui_View {
	view := Gui_View{error = .None}
	gui_bytes, found := render_asset_bytes(assets, "data/gui/gui.cif")
	layout_bytes, layout_found := render_asset_bytes(assets, "data/gui/layout.cif")
	if !found || !layout_found { view.error = .Missing_Asset; return view }
	gui, error := parse_gui(gui_bytes, layout_bytes, allocator)
	if error != .None { view.error = .Invalid_Definition; return view }
	view.gui = gui
	if reference_error := validate_gui_references(&gui); reference_error != .None {
		view.error = .Invalid_Definition
		return view
	}
	view.screens = make([dynamic]int, allocator)
	view.all_screens = make([dynamic]int, allocator)
	view.libraries = make([dynamic]Named_Bmd, allocator)
	view.fonts = make([dynamic]Named_Fnt, allocator)
	view.palettes = make([dynamic]Gui_Palette, allocator)
	view.backgrounds = make([dynamic]Gui_Background, allocator)
	view.previews = make([dynamic]Gui_Preview, allocator)
	view.preview_paths = make([dynamic]Gui_Preview_Path, allocator)
	view.graphics = make([dynamic]Gui_Graphic, allocator)
	palette_bytes, palette_found := render_asset_bytes(assets, GUI_SYSTEM_PALETTE_PATH)
	if !palette_found { view.error = .Missing_Asset; return view }
	palette_image, palette_error := parse_pcx(palette_bytes, context.temp_allocator)
	if palette_error != .None { view.error = .Invalid_Image; return view }
	view.active_palette = palette_image.palette
	view.has_active_palette = true
	destroy_pcx(&palette_image, context.temp_allocator)
	view.viking_kind = 18
	view.viking_frame = 460
	language_path, language_found := gui_default_language_path(&view.gui)
	if !language_found { view.error = .Invalid_Definition; return view }
	language_bytes, language_asset_found := render_asset_bytes(assets, gui_archive_path(language_path))
	if !language_asset_found { view.error = .Missing_Asset; return view }
	language, language_error := parse_language_table(language_bytes, allocator)
	if language_error != .None { view.error = .Invalid_Definition; return view }
	view.language = language
	view.language_path = language_path
	view.has_language = true
	for &section, i in gui.definition.sections {
		if section.kind == "GUI_SCREEN" { append(&view.all_screens, i) }
	}
	for screen in view.all_screens { append(&view.screens, screen) }
	view.scenarios = load_gui_scenarios(assets, allocator)
	for family in ([3][2]string{
		{MVP_TUTORIALS_DIR, "tutorial"},
		{MVP_SCENARIOS_DIR, "scenario"},
		{MVP_FREEPLAY_DIR, "freeplay"},
	}) {
		kind := family[1] == "tutorial" ? Gui_Row_Family.Tutorial : (family[1] == "scenario" ? Gui_Row_Family.Beginner : Gui_Row_Family.Freeplay)
		mvp_rows := load_mvp_rows(family[0], kind, allocator)
		for row in mvp_rows { append(&view.scenarios, row) }
		delete(mvp_rows)
	}
	return view
}

destroy_gui_view :: proc(view: ^Gui_View) {
	if view.layer.id != 0 {
		rl.UnloadRenderTexture(view.layer)
		view.layer = rl.RenderTexture{}
		view.layer_width, view.layer_height = 0, 0
	}
	for &preview in view.previews { unload_texture(&preview.texture) }
	delete(view.previews)
	for &cached in view.preview_paths {
		delete(cached.source)
		delete(cached.path)
	}
	delete(view.preview_paths)
	for &graphic in view.graphics { unload_texture(&graphic.texture) }
	delete(view.graphics)
	for &font in view.fonts { destroy_fnt(&font.font) }
	delete(view.fonts)
	for &library in view.libraries { destroy_bmd(&library.library) }
	delete(view.libraries)
	for &background in view.backgrounds { unload_texture(&background.texture) }
	delete(view.backgrounds)
	delete(view.palettes)
	delete(view.screens)
	delete(view.all_screens)
	for &row in view.scenarios {
		delete(row.name)
		delete(row.description)
		delete(row.source)
	}
	delete(view.scenarios)
	if view.has_language { destroy_language_table(&view.language) }
	destroy_gui(&view.gui)
	view^ = Gui_View{}
}

// scenario_row_from_definition reads the `sn 0 "<name>"` and first `s
// "<description>"` fields that every installed map text file declares.
scenario_row_from_definition :: proc(definition: ^Definition) -> (name, description: string, ok: bool) {
	for &section in definition.sections {
		for &field in section.fields {
			if field.key == "sn" && len(field.args) == 2 && field.args[0] == "0" { name = field.args[1] }
			if field.key == "s" && len(field.args) == 1 && name != "" && description == "" { description = field.args[0] }
		}
	}
	return name, description, name != ""
}

// load_gui_scenarios collects the scenario rows installed under data_m. The
// list order is the original entry order, which keeps the viewer stable.
// The focused menu mode presents exactly these declared screens. The names come
// from the GUI declaration (`NAME "..."`), not from a compiled screen order.
GUI_FOCUSED_SCREEN_NAMES :: [6]string{
	"Main Screen",
	"Singleplayer Screen",
	"Single Tutorial Screen",
	"Select Easy Map Screen",
	"Select Map Screen",
	// The player selection screen (lobby.odin) the two map lists open.
	"MP Lobby",
}

// gui_focused_screen_indices resolves the focused menu set from the declared
// sections. A missing screen is reported instead of being silently dropped.
gui_focused_screen_indices :: proc(sections: []Definition_Section, allocator := context.allocator) -> (rows: [dynamic]int, missing: int) {
	rows = make([dynamic]int, 0, len(GUI_FOCUSED_SCREEN_NAMES), allocator)
	for wanted in GUI_FOCUSED_SCREEN_NAMES {
		found := -1
		for &section, index in sections {
			if section.kind != "GUI_SCREEN" { continue }
			name, ok := section_name(&section)
			if !ok { continue }
			if entry_name_equal(name, wanted) { found = index; break }
		}
		if found < 0 { missing += 1 } else { append(&rows, found) }
	}
	return rows, missing
}

// gui_apply_screen_set swaps the navigation set between the focused menus and
// every declared screen, keeping the selection valid.
gui_apply_screen_set :: proc(view: ^Gui_View, focused: bool) -> (missing: int) {
	clear(&view.screens)
	if focused {
		rows, absent := gui_focused_screen_indices(view.gui.definition.sections[:], context.allocator)
		defer delete(rows)
		for row in rows { append(&view.screens, row) }
		missing = absent
		view.focused = true
	} else {
		for screen in view.all_screens { append(&view.screens, screen) }
		view.focused = false
	}
	view.selected = 0
	return missing
}

// The Beginner Scenarios screen lists the installed scenario texts whose declared
// name carries the beginner marker; the original membership is not compiled into
// the executable but written into those files. Screen identity comes from the
// declared section name.
SCENARIO_BEGINNER_MARKER :: "(for beginners)"
GUI_LISTBOX_FONT_STYLE :: "Font White"
// The listbox scrollbar is not a declared control: the original list routine
// draws it from the shared GUI library, whose vertical track (sprite 39,
// 7x319) and thumb (sprite 40, 6x150) match the line and grip visible beside
// the installed list. Placement follows that measured geometry.
GUI_SCROLLBAR_LIBRARY :: "GUI\\Graphics\\gui_rahmen_packed.bmd"
GUI_SCROLLBAR_STYLE :: "Default"
GUI_SCROLLBAR_TRACK_SPRITE :: 39
GUI_SCROLLBAR_THUMB_SPRITE :: 40
GUI_SCROLLBAR_GAP :: 17
GUI_LISTBOX_SELECTED_FONT_STYLE :: "Font Orange"
GUI_LISTBOX_HOVER_FONT_STYLE :: "Font White"
// Hovered text keeps the white fill and changes only its outline to the red tone of
// the red font palette (Palette_Font_Red entry 60 = 126,0,0).
GUI_HOVER_OUTLINE :: rl.Color{126, 0, 0, 255}

// Every GUI control declares its font name as its second argument.
gui_control_font_name :: proc(field: ^Definition_Field) -> string {
	if len(field.args) > 1 { return field.args[1] }
	return ""
}

gui_screen_lists_beginner_scenarios :: proc(name: string) -> bool {
	low := strings.to_lower(name, context.temp_allocator)
	return strings.contains(low, "easy map")
}

// Which installed rows a screen's listbox shows. The original fills the list at
// runtime from the map family the screen belongs to: the Beginner Scenarios screen
// lists the beginner texts, the single-player Tutorial screen lists the tutorial
// texts (`data_m\i_*_txt.cif`), and other listboxes fall back to every installed
// scenario text.
Gui_Row_Family :: enum {
	Installed,
	Tutorial,
	Beginner,
	Freeplay,
}

Gui_Row_Filter :: enum {
	All,
	Beginner,
	Tutorial,
	Freeplay,
}

gui_screen_row_filter :: proc(name: string) -> Gui_Row_Filter {
	low := strings.to_lower(name, context.temp_allocator)
	if strings.contains(low, "easy map") { return .Beginner }
	if strings.contains(low, "tutorial") { return .Tutorial }
	if strings.contains(low, "select map") { return .Freeplay }
	return .All
}

scenario_row_is_tutorial :: proc(row: Gui_Scenario_Row) -> bool {
	return row.family == .Tutorial
}

scenario_row_is_beginner :: proc(row: Gui_Scenario_Row) -> bool {
	return row.family == .Beginner
}

load_gui_scenarios :: proc(assets: ^Render_Assets, allocator := context.allocator) -> [dynamic]Gui_Scenario_Row {
	rows := make([dynamic]Gui_Scenario_Row, 0, 16, allocator)
	for entry in assets.maps.entries {
		low := strings.to_lower(entry.name, context.temp_allocator)
		if !strings.has_suffix(low, ".cif") || !strings.has_suffix(low, "txt.cif") { continue }
		bytes, found := archive_read(&assets.maps, entry.name)
		if !found { continue }
		definition, error := parse_definition(bytes)
		if error != .None { continue }
		name, description, ok := scenario_row_from_definition(&definition)
		if ok {
			append(&rows, Gui_Scenario_Row{
				name = strings.clone(name, allocator),
				description = strings.clone(description, allocator),
				source = strings.clone(entry.name, allocator),
			})
		}
		destroy_definition(&definition)
	}
	// Stable name order so captures and tests do not depend on archive order.
	for i in 1 ..< len(rows) {
		value := rows[i]
		j := i
		for j > 0 && strings.compare(rows[j - 1].name, value.name) > 0 {
			rows[j] = rows[j - 1]
			j -= 1
		}
		rows[j] = value
	}
	return rows
}

// gui_palette_button reads the declared board artwork of a campaign segment.
gui_palette_button :: proc(field: ^Definition_Field) -> (library: string, sprite: int, ok: bool) {
	if field == nil || len(field.args) < 13 { return "", 0, false }
	library = field.args[10]
	sprite, ok = definition_integer(field.args[12])
	return library, sprite, ok && library != ""
}

gui_style_path :: proc(gui: ^Gui, name: string) -> (string, bool, bool) {
	for &section in gui.definition.sections {
		if section.kind != "REMAPTABLESET" && section.kind != "PALETTESET" { continue }
		section_name_value, ok := section_name(&section)
		if !ok || !entry_name_equal(section_name_value, name) { continue }
		key := "REMAPTABLE"
		if section.kind == "PALETTESET" { key = "PALETTE" }
		for field in section.fields {
			if field.key == key && len(field.args) == 1 {
				return field.args[0], section.kind == "REMAPTABLESET", true
			}
		}
	}
	return "", false, false
}

// gui_style_path_at returns the palette record declared for one control state.
// Styles whose records repeat the same file (MainDisplay, Shield_Top, Arrow,
// Box) have no per-state colour variation; styles such as Campaign declare
// distinct MouseOver and Pressed palettes.
gui_style_path_at :: proc(gui: ^Gui, name: string, state: int) -> (path: string, remapped: bool, found: bool) {
	selected := ""
	for &section in gui.definition.sections {
		if section.kind != "REMAPTABLESET" && section.kind != "PALETTESET" { continue }
		section_name_value, ok := section_name(&section)
		if !ok || !entry_name_equal(section_name_value, name) { continue }
		key := "REMAPTABLE"
		if section.kind == "PALETTESET" { key = "PALETTE" }
		record := 0
		for field in section.fields {
			if field.key != key || len(field.args) != 1 { continue }
			if record == 0 { selected = field.args[0] }
			if record == state { return field.args[0], section.kind == "REMAPTABLESET", true }
			record += 1
		}
		if selected != "" { return selected, section.kind == "REMAPTABLESET", true }
	}
	return "", false, false
}

gui_cached_palette :: proc(view: ^Gui_View, assets: ^Render_Assets, style: string, state := 0) -> (int, bool) {
	path, remapped, found := gui_style_path_at(&view.gui, style, state)
	if !found { return 0, false }
	for palette, i in view.palettes {
		if palette.has_remap == remapped && entry_name_equal(palette.path, path) {
			return i, true
		}
	}
	bytes, asset_found := render_asset_bytes(assets, gui_archive_path(path))
	if !asset_found { return 0, false }
	palette := Gui_Palette{path = path, has_remap = remapped}
	if extension_is(path, ".bmp") {
		image, error := parse_bmp(bytes, context.temp_allocator)
		if error != .None || image.bits_per_pixel != 8 { return 0, false }
		defer destroy_bmp(&image, context.temp_allocator)
		palette.colors = image.palette
	} else {
		image, error := parse_pcx(bytes, context.temp_allocator)
		if error != .None { return 0, false }
		defer destroy_pcx(&image, context.temp_allocator)
		palette.colors = image.palette
	}
	// The common 16-bit drawer resolves each composed pixel index through the
	// drawing palette object selected at 0x485452-0x48547f and converted to
	// display-format words by 0x483b90: `mov ax, word ptr [edi + eax*2]` at
	// 0x485554. That object is the style record's retained PCX palette, so the
	// authored colour is used exactly. The weighted nearest-colour table built by
	// 0x44760e/0x483f20 maps a source index into the *8-bit display* palette and
	// is only needed when the destination surface is an 8-bit index buffer
	// (0x485360 stores the composed index directly). This renderer draws 32-bit
	// RGB, so it follows the palette-resolved path. The small palette PCX raster
	// is not a sprite-index lookup table either way.
	append(&view.palettes, palette)
	return len(view.palettes) - 1, true
}

gui_background :: proc(view: ^Gui_View, assets: ^Render_Assets, path: string) -> (int, bool) {
	for background, i in view.backgrounds {
		if entry_name_equal(background.path, path) { return i, background.texture.id != 0 }
	}
	append(&view.backgrounds, Gui_Background{path = path})
	result := len(view.backgrounds) - 1
	bytes, found := render_asset_bytes(assets, gui_archive_path(path))
	if !found { return result, false }
	image, error := parse_bmp(bytes, context.temp_allocator)
	// The main menu uses 24-bit RGB; Demo Start/Demo End use the equally
	// supported indexed 8-bit BMP variant. parse_bmp resolves both to top-down
	// RGB pixels using the file's own palette.
	if error != .None { return result, false }
	defer destroy_bmp(&image, context.temp_allocator)
	pixels := make([]rl.Color, len(image.pixels), context.temp_allocator)
	defer delete(pixels, context.temp_allocator)
	for color, i in image.pixels { pixels[i] = rl.Color{color.r, color.g, color.b, 255} }
	view.backgrounds[result].texture = upload_rgba(image.width, image.height, pixels)
	return result, view.backgrounds[result].texture.id != 0
}

upload_palette_pixels :: proc(width, height: int, source: []u8, palette: ^Gui_Palette) -> rl.Texture {
	pixels := make([]rl.Color, width * height, context.temp_allocator)
	defer delete(pixels, context.temp_allocator)
	for value, i in source {
		color, opaque := gui_palette_pixel(&palette.colors, value)
		if opaque {
			pixels[i] = rl.Color{color.r, color.g, color.b, 255}
		} else {
			pixels[i] = rl.Color{0, 0, 0, 0}
		}
	}
	return upload_rgba(width, height, pixels)
}

gui_named_library :: proc(view: ^Gui_View, path: string) -> (^Bmd_File, bool) {
	for &named in view.libraries {
		if entry_name_equal(named.name, path) { return &named.library, true }
	}
	return nil, false
}

gui_graphic :: proc(view: ^Gui_View, assets: ^Render_Assets, library: string, sprite: int, style: string, state := 0) -> (int, bool) {
	for graphic, i in view.graphics {
		if graphic.sprite == sprite && graphic.state == state && entry_name_equal(graphic.library, library) && entry_name_equal(graphic.style, style) {
			if graphic.texture.id == 0 { view.unresolved += 1 }
			return i, graphic.texture.id != 0
		}
	}
	entry := Gui_Graphic{library = library, sprite = sprite, style = style, state = state}
	append(&view.graphics, entry)
	result := len(view.graphics) - 1
	bmd, exists := gui_named_library(view, library)
	if !exists {
		found, error := find_gui_bmd(&assets.data, &view.libraries, library)
		if !found || error != .None { view.unresolved += 1; return result, false }
		bmd, _ = gui_named_library(view, library)
	}
	if sprite < 0 || sprite >= len(bmd.sprites) { view.unresolved += 1; return result, false }
	palette_index, palette_found := gui_cached_palette(view, assets, style, state)
	if !palette_found { view.unresolved += 1; return result, false }
	sprite_ptr := &bmd.sprites[sprite]
	texture := upload_palette_pixels(sprite_ptr.width, sprite_ptr.height, sprite_ptr.pixels, &view.palettes[palette_index])
	view.graphics[result].texture = texture
	view.graphics[result].hotspot = Terrain_Point{int(sprite_ptr.hotspot_x), int(sprite_ptr.hotspot_y)}
	view.graphics[result].width = sprite_ptr.width
	view.graphics[result].height = sprite_ptr.height
	return result, texture.id != 0
}

// gui_display_text collapses runs of whitespace: the installed row texts carry
// doubled spaces ("Bone Valley  (for beginners)") that the reference list shows as
// a single space.
gui_display_text :: proc(text: string, allocator := context.temp_allocator) -> string {
	buffer := make([dynamic]u8, 0, len(text), allocator)
	pending_space := false
	for index in 0 ..< len(text) {
		value := text[index]
		if value == u8(32) || value == u8(9) || value == u8(10) || value == u8(13) {
			pending_space = len(buffer) > 0
			continue
		}
		if pending_space {
			append(&buffer, u8(32))
			pending_space = false
		}
		append(&buffer, value)
	}
	return string(buffer[:])
}

// gui_preview_stem maps an installed row source (`data_m_010_etxt.cif`) to the
// map preview picture stem (`f_010`).
gui_preview_stem :: proc(source: string, allocator := context.temp_allocator) -> (string, bool) {
	low := strings.to_lower(source, allocator)
	name := low
	for index := len(name) - 1; index >= 0; index -= 1 {
		if name[index] == u8(47) || name[index] == u8(92) {
			name = name[index + 1:]
			break
		}
	}
	if !strings.has_suffix(name, "txt.cif") { return "", false }
	name = name[:len(name) - len("txt.cif")]
	if strings.has_suffix(name, "_e") { name = name[:len(name) - 2] }
	if strings.has_suffix(name, "_") { name = name[:len(name) - 1] }
	if name == "" { return "", false }
	return name, true
}

// gui_script_path maps a row source to the mission script beside it
// (data_m/f_010_etxt.cif -> data_m/f_010_e.cif).
gui_script_path :: proc(source: string, allocator := context.temp_allocator) -> (string, bool) {
	low := strings.to_lower(source, allocator)
	if !strings.has_suffix(low, "txt.cif") { return "", false }
	stem := source[:len(source) - len("txt.cif")]
	// The text file is <script>_txt.cif, so the script keeps the stem minus the
	// separator underscore (i_001_txt.cif -> i_001.cif, f_010_etxt.cif -> f_010_e.cif).
	if len(stem) > 0 && stem[len(stem) - 1] == '_' { stem = stem[:len(stem) - 1] }
	if stem == "" { return "", false }
	return fmt.aprintf("%s.cif", stem), true
}

// preview_archive_path makes a declared picture path safe for the archive reader
// (data_m\F_010.pcx -> data_m/F_010.pcx).
preview_archive_path :: proc(path: string, allocator := context.temp_allocator) -> string {
	buffer := make([dynamic]u8, 0, len(path), allocator)
	for index in 0 ..< len(path) {
		value := path[index]
		if value == u8(92) { value = u8(47) }
		append(&buffer, value)
	}
	return string(buffer[:])
}

// gui_preview_path resolves the preview picture a row shows. The mission script
// declares it (`MapPicture data_m\I_001.pcx`), which is why every tutorial row shows
// the same picture; rows whose script has no MapPicture fall back to <map>.pcx.
gui_preview_path :: proc(view: ^Gui_View, assets: ^Render_Assets, row: ^Gui_Scenario_Row) -> (string, bool) {
	if row.preview_path != "" { return preview_archive_path(row.preview_path), true }
	source := row.source
	for cached in view.preview_paths {
		if entry_name_equal(cached.source, source) { return cached.path, cached.path != "" }
	}
	path := ""
	if script, has_script := gui_script_path(source); has_script {
		if bytes, found := archive_read(&assets.maps, script); found {
			if definition, parse_error := parse_definition(bytes); parse_error == .None {
				for &section in definition.sections {
					for &field in section.fields {
						if len(field.args) >= 1 && entry_name_equal(field.key, "MapPicture") {
							path = preview_archive_path(field.args[0])
						}
					}
				}
				destroy_definition(&definition)
			}
		}
	}
	if path == "" {
		if stem, has_stem := gui_preview_stem(source); has_stem {
			path = fmt.aprintf("data_m/%s.pcx", stem)
		}
	}
	append(&view.preview_paths, Gui_Preview_Path{
		source = strings.clone(source, context.allocator),
		path = strings.clone(path, context.allocator),
	})
	return view.preview_paths[len(view.preview_paths) - 1].path, path != ""
}

// gui_map_preview loads the selected map's preview picture from the map archive.
gui_map_preview :: proc(view: ^Gui_View, assets: ^Render_Assets, path: string) -> (int, bool) {
	for preview, i in view.previews {
		if entry_name_equal(preview.path, path) { return i, preview.texture.id != 0 }
	}
	append(&view.previews, Gui_Preview{path = strings.clone(path, context.allocator)})
	result := len(view.previews) - 1
	bytes, found := archive_read(&assets.maps, path)
	if !found { return result, false }
	image, error := parse_pcx(bytes, context.temp_allocator)
	if error != .None { return result, false }
	defer destroy_pcx(&image, context.temp_allocator)
	// The preview parchment carries its own palette; palette index zero is the
	// transparent surround.
	texture := upload_pcx(&image, true, context.temp_allocator)
	if texture.id == 0 { return result, false }
	view.previews[result].texture = texture
	return result, true
}

draw_gui_graphic :: proc(graphic: ^Gui_Graphic, x, y: f32, scale: f32, center := false) {
	if graphic.texture.id == 0 { return }
	position := rl.Vector2{x, y}
	if center {
		// GUI control coordinates denote the control centre and BMD hotspot
		// values are signed offsets to the sprite's top-left. Title sprite 16,
		// for example, is 371x75 with hotspot (-186,-38), which places it at
		// the declared (250,0) corner of its 374x76 centred control.
		position.x += f32(graphic.hotspot.x) * scale
		position.y += f32(graphic.hotspot.y) * scale
	}
	rl.DrawTextureEx(graphic.texture, position, 0, scale, rl.WHITE)
}

// gui_custom_field_is_board reports whether a custom field declares full-board
// artwork. The campaign board overlaps its own title plaque, so board sprites
// are drawn as a background layer before the remaining controls.
gui_custom_field_is_board :: proc(view: ^Gui_View, assets: ^Render_Assets, field: ^Definition_Field) -> bool {
	if field == nil || len(field.args) < 12 { return false }
	if field.key != "GUI_FIELD_CUSTOM" && field.key != "GUI_FIELD_CUSTOM_O" { return false }
	sprite, ok := definition_integer(field.args[11])
	if !ok { return false }
	index, loaded := gui_graphic(view, assets, field.args[10], sprite, field.args[6])
	if !loaded { return false }
	graphic := view.graphics[index]
	// Board artwork spans most of the 800x600 screen (540x479); title plaques and
	// icons are much smaller even when they are wide.
	return graphic.width >= 400 && graphic.height >= 300
}

// draw_gui_graphic_fitted fits a GUI sprite inside its declared rectangle.
// Custom-field hotspots are -(sprite width/2), -(sprite height/2) for centred
// icons and small offsets for full-board sprites, so centring the sprite in the
// rectangle reproduces both cases; palette-button map fragments instead use
// their hotspots as offsets from the board origin.
draw_gui_graphic_fitted :: proc(graphic: ^Gui_Graphic, rectangle: rl.Rectangle, scale: f32) {
	if graphic.texture.id == 0 { return }
	position := rl.Vector2{
		rectangle.x + (rectangle.width - f32(graphic.width) * scale) / 2,
		rectangle.y + (rectangle.height - f32(graphic.height) * scale) / 2,
	}
	rl.DrawTextureEx(graphic.texture, position, 0, scale, rl.WHITE)
}

gui_named_font :: proc(view: ^Gui_View, path: string) -> (^Fnt_File, bool) {
	for &named in view.fonts {
		if entry_name_equal(named.name, path) { return &named.font, true }
	}
	return nil, false
}

// Declared GUI font names carry the pixel size of the face they name
// ("Papyrus16_NoBackground" -> 16). Menu text is drawn with raylib's own default
// font: the declared sizes and control rectangles still drive placement, while
// original FNT glyph shapes are not reproduced this pass. Text sizes stay on
// multiples of ten like the viewer chrome.
GUI_DEFAULT_TEXT_SIZE :: 20
GUI_TITLE_TEXT_SIZE :: 30
GUI_TEXT_SIZE_STEP :: 10

gui_font_size :: proc(path: string, fallback := GUI_DEFAULT_TEXT_SIZE) -> int {
	low := strings.to_lower(path, context.temp_allocator)
	for i := 0; i < len(low); i += 1 {
		if low[i] < '0' || low[i] > '9' { continue }
		start := i
		end := i
		for end < len(low) && low[end] >= '0' && low[end] <= '9' { end += 1 }
		if value, ok := definition_integer(low[start:end]); ok && value > 0 && value <= 96 {
			return gui_text_size_step(value)
		}
		i = end
	}
	return gui_text_size_step(fallback)
}

// The plaque headings declare the "Headline" face rather than a digit-sized
// Papyrus name; the reference headings are twice the body height.
gui_font_is_headline :: proc(path: string) -> bool {
	return strings.contains(strings.to_lower(path, context.temp_allocator), "headline")
}

// Declared sizes and the viewer chrome stay on multiples of ten.
gui_text_size_step :: proc(value: int) -> int {
	stepped := ((value + GUI_TEXT_SIZE_STEP / 2) / GUI_TEXT_SIZE_STEP) * GUI_TEXT_SIZE_STEP
	return clamp(stepped, GUI_TEXT_SIZE_STEP, 90)
}

// Text colours follow the reference artwork: white fill with a grey outline for
// ordinary labels and headlines, the orange ramp for the selected row.
gui_text_colors :: proc(style: string) -> (fill, outline: rl.Color) {
	low := strings.to_lower(style, context.temp_allocator)
	switch {
	case strings.contains(low, "orange"):
		return rl.Color{196, 134, 32, 255}, rl.Color{58, 38, 10, 255}
	case strings.contains(low, "red"):
		// Hovered list rows use the red ramp in the reference captures.
		return rl.Color{196, 64, 52, 255}, rl.Color{58, 16, 12, 255}
	case strings.contains(low, "grey"), strings.contains(low, "gray"):
		return rl.Color{205, 205, 205, 255}, rl.Color{70, 70, 70, 255}
	case strings.contains(low, "black"):
		return rl.Color{40, 40, 40, 255}, rl.Color{200, 200, 200, 255}
	}
	return rl.WHITE, rl.Color{128, 120, 110, 255}
}

Gui_Text_Vertical :: enum {
	Top,
	Centre,
	Bottom,
}

// gui_text_lines packs text into lines that fit a width, so long map or mission
// names wrap instead of spilling outside the parchment.
gui_text_lines :: proc(font_name, text: string, max_width, scale: f32, allocator := context.temp_allocator) -> [dynamic]string {
	lines := make([dynamic]string, 0, 4, allocator)
	size := f32(gui_font_size(font_name)) * scale
	if size < 1 || max_width <= 0 || text == "" { return lines }
	spacing := max(f32(1), size / 20)
	line_start := 0
	line_end := 0
	line_width := f32(0)
	count := 0
	word_start := 0
	for index := 0; index <= len(text); index += 1 {
		if index < len(text) && text[index] != u8(32) { continue }
		if index > word_start {
			width := rl.MeasureTextEx(rl.GetFontDefault(), strings.clone_to_cstring(text[word_start:index], context.temp_allocator), size, spacing).x
			gap := count > 0 ? spacing : f32(0)
			if count > 0 && line_width + gap + width > max_width {
				append(&lines, text[line_start:line_end])
				line_start = word_start
				line_width = width
				count = 1
			} else {
				if count == 0 { line_start = word_start }
				line_width += gap + width
				count += 1
			}
			line_end = index
		}
		word_start = index + 1
	}
	if count > 0 { append(&lines, text[line_start:line_end]) }
	return lines
}

// draw_gui_label_wrapped draws a bottom-aligned label, wrapping long names into
// extra lines above the last one.
draw_gui_label_wrapped :: proc(font_name, style_name, text: string, rectangle: rl.Rectangle, scale: f32) {
	if text == "" { return }
	size := f32(gui_font_size(font_name)) * scale
	if size < 1 { return }
	spacing := max(f32(1), size / 20)
	line_height := size + spacing * 2
	lines := gui_text_lines(font_name, text, f32(rectangle.width) - 8 * scale, scale)
	defer delete(lines)
	_, outline := gui_text_colors(style_name)
	fill, _ := gui_text_colors(style_name)
	for line, index in lines {
		width := rl.MeasureTextEx(rl.GetFontDefault(), strings.clone_to_cstring(line, context.temp_allocator), size, spacing).x
		x := math.round(rectangle.x + (rectangle.width - width) / 2)
		y := math.round(rectangle.y + rectangle.height - f32(len(lines) - index) * line_height)
		draw_gui_text_outline(line, x, y, size, spacing, outline)
		rl.DrawTextEx(rl.GetFontDefault(), strings.clone_to_cstring(line, context.temp_allocator), rl.Vector2{x, y}, size, spacing, fill)
	}
}

gui_text_placement :: proc(font_name, text: string, rectangle: rl.Rectangle, scale: f32, offset: rl.Vector2, vertical := Gui_Text_Vertical.Centre) -> (x, y, size, spacing: f32) {
	size = f32(gui_font_size(font_name, gui_font_is_headline(font_name) ? GUI_TITLE_TEXT_SIZE : GUI_DEFAULT_TEXT_SIZE)) * scale
	if size < 1 { return }
	// The reference's script face has tight tracking; raylib's default face at
	// size/10 spacing runs wider than the original rows.
	spacing = max(f32(1), size / 20)
	measured := rl.MeasureTextEx(rl.GetFontDefault(), strings.clone_to_cstring(text, context.temp_allocator), size, spacing)
	x = f32(rectangle.x) + (f32(rectangle.width) - measured.x) / 2 + offset.x * scale
	// Controls centre their label inside the declared rectangle: the original
	// menu rows sit 23 px below a 60 px-high button rect, which is exactly the
	// centred position (measured against the supplied captures).
	top := f32(rectangle.y)
	if vertical == .Bottom {
		top += f32(rectangle.height) - size * 1.7
	}
	if vertical == .Centre {
		// Centre the glyph ink, not the font's padded box: raylib reports a box
		// taller than the drawn capitals, so centring the box leaves the text
		// visibly low on the title plaque.
		ink := size * 0.7
		ink_padding := size * 0.37
		top += (f32(rectangle.height) - ink) / 2 - ink_padding
	}
	y = top + offset.y * scale
	// Rows sit at fractional offsets (pitch/3); snapping to whole pixels keeps every
	// glyph rasterised identically instead of some rows looking bolder or taller.
	x = math.round(x)
	y = math.round(y)
	return
}

draw_gui_text :: proc(font_name, style_name: string, text: string, rectangle: rl.Rectangle, scale: f32, offset := rl.Vector2{}, vertical := Gui_Text_Vertical.Centre, outline_override := rl.Color{}) {
	if text == "" { return }
	x, y, size, spacing := gui_text_placement(font_name, text, rectangle, scale, offset, vertical)
	if size < 1 { return }
	_, outline := gui_text_colors(style_name)
	if outline_override.a != 0 { outline = outline_override }
	draw_gui_text_outline(text, x, y, size, spacing, outline)
	fill, _ := gui_text_colors(style_name)
	rl.DrawTextEx(rl.GetFontDefault(), strings.clone_to_cstring(text, context.temp_allocator), rl.Vector2{x, y}, size, spacing, fill)
}

draw_gui_text_outline :: proc(text: string, x, y, size, spacing: f32, outline: rl.Color) {
	// One pixel is what the reference outline measures; scaling it with the font made
	// the substituted face look bolder than the original's script face.
	thickness := f32(1)
	for dy in ([3]f32{-thickness, 0, thickness}) {
		for dx in ([3]f32{-thickness, 0, thickness}) {
			if dx == 0 && dy == 0 { continue }
			rl.DrawTextEx(rl.GetFontDefault(), strings.clone_to_cstring(text, context.temp_allocator), rl.Vector2{x + dx, y + dy}, size, spacing, outline)
		}
	}
}

find_gui_layout :: proc(gui: ^Gui, name: string) -> (^Gui_Layout, bool) {
	for &layout in gui.layouts {
		if entry_name_equal(layout.name, name) { return &layout, true }
	}
	return nil, false
}

draw_gui_layout :: proc(view: ^Gui_View, assets: ^Render_Assets, field: ^Definition_Field, rectangle: rl.Rectangle, scale: f32, style: string) {
	layout_name := field.args[1]
	layout, found := find_gui_layout(&view.gui, layout_name)
	if !found { view.unresolved += 1; return }
	if !gui_layout_has_background(layout) { return }
	left_width := f32(layout.parts[0].width) * scale
	top_height := f32(layout.parts[0].height) * scale
	right_width := f32(layout.parts[2].width) * scale
	bottom_height := f32(layout.parts[6].height) * scale
	for &part, i in layout.parts {
		if !part.has_sprite { continue }
		graphic_index, ok := gui_graphic(view, assets, part.library, part.sprite, style)
		if !ok { continue }
		graphic := &view.graphics[graphic_index]
		col, row := i % 3, i / 3
		x := rectangle.x
		y := rectangle.y
		width := f32(part.width) * scale
		height := f32(part.height) * scale
		if col == 1 {
			x += left_width
			width = rectangle.width - left_width - right_width
		} else if col == 2 {
			x = rectangle.x + rectangle.width - right_width
		}
		if row == 1 {
			y += top_height
			height = rectangle.height - top_height - bottom_height
		} else if row == 2 {
			y = rectangle.y + rectangle.height - bottom_height
		}
		if width <= 0 || height <= 0 { continue }
		// Declared part height includes layout margins and can exceed the actual
		// bitmap. Sample only the real sprite, subtract its original hotspot, and
		// repeat only along centre axes; corners and the installed top-row artwork
		// must never acquire a second partial vertical tile.
		tile_w := f32(graphic.width) * scale
		tile_h := f32(graphic.height) * scale
		if tile_w <= 0 || tile_h <= 0 { continue }
		anchor_x := x - f32(graphic.hotspot.x) * scale
		anchor_y := y - f32(graphic.hotspot.y) * scale
		repeat_x, repeat_y := gui_layout_tile_axes(i)
		for yy := f32(0); ; yy += tile_h {
			for xx := f32(0); ; xx += tile_w {
				draw_w := min(tile_w, width - xx)
				draw_h := min(tile_h, height - yy)
				if draw_w > 0 && draw_h > 0 {
					source := rl.Rectangle{0, 0, f32(graphic.width) * draw_w / tile_w, f32(graphic.height) * draw_h / tile_h}
					destination := rl.Rectangle{anchor_x + xx, anchor_y + yy, draw_w, draw_h}
					rl.DrawTexturePro(graphic.texture, source, destination, rl.Vector2{}, 0, rl.WHITE)
				}
				if !repeat_x || xx + tile_w >= width { break }
			}
			if !repeat_y || yy + tile_h >= height { break }
		}
	}
}

select_gui_viking_sequence :: proc(view: ^Gui_View, kind: int) {
	sequence, valid := gui_viking_sequence(kind)
	if !valid { return }
	view.viking_kind = kind
	view.viking_frame = sequence.first
	view.viking_next_frame = rl.GetTime() + GUI_ANIMATION_FRAME_SECONDS
}

advance_gui_viking :: proc(view: ^Gui_View) {
	sequence, valid := gui_viking_sequence(view.viking_kind)
	if !valid || sequence.first == sequence.last { return }
	now := rl.GetTime()
	// The original compares the current tick against the previous tick plus
	// 0x47 ms, advances at most one frame per update, and holds the last frame.
	if view.viking_next_frame > 0 && now > view.viking_next_frame && view.viking_frame < sequence.last {
		view.viking_frame += 1
		view.viking_next_frame = now + GUI_ANIMATION_FRAME_SECONDS
	}
}

draw_gui_viking :: proc(view: ^Gui_View, assets: ^Render_Assets, origin: rl.Vector2, width, height: int, scale: f32) {
	advance_gui_viking(view)
	sequence, valid := gui_viking_sequence(view.viking_kind)
	if !valid { view.unresolved += 1; return }
	index, loaded := gui_graphic(view, assets, sequence.library, view.viking_frame, sequence.palette)
	if !loaded { return }
	graphic := &view.graphics[index]
	// The menu manager's bottom-origin composition aligns the 385-pixel-tall
	// Pause1 bitmap at y=215 in the original 600-pixel viewport (not y=385,
	// which would incorrectly substitute hotspot_y for the bitmap height).
	position := rl.Vector2{origin.x - f32(graphic.hotspot.x) * scale, origin.y + f32(gui_viking_bottom_origin(height, graphic.height)) * scale}
	rl.BeginScissorMode(i32(origin.x), i32(origin.y), i32(f32(width) * scale), i32(f32(height) * scale))
	rl.DrawTextureEx(graphic.texture, position, 0, scale, rl.WHITE)
	rl.EndScissorMode()
}

// draw_gui_listbox_rows renders installed scenario rows inside a declared
// listbox. Row spacing comes from the control's own declaration (the beginner
// listbox declares 30) and the selected row uses the Font Orange style, whose
// palette matches the highlighted row colour in the original capture.
draw_gui_listbox_rows :: proc(view: ^Gui_View, assets: ^Render_Assets, field: ^Definition_Field, rectangle: rl.Rectangle, scale: f32, filter: Gui_Row_Filter) {
	if len(view.scenarios) == 0 || len(field.args) < 8 { return }
	// Row spacing comes from the control's own declaration (the beginner listbox
	// declares 30) and the declared font name supplies the text size.
	row_spacing := 30
	if value, ok := definition_integer(field.args[10]); ok && value > 0 { row_spacing = value }
	row_height := f32(row_spacing) * scale
	if row_height <= 0 { return }
	// The reference's first row starts at the top of the declared list rectangle,
	// not a third of a row down.
	first_offset := f32(3) * scale
	visible := int(rectangle.height / row_height)
	if visible <= 0 { return }
	row_font := gui_control_font_name(field)
	visible_rows := gui_visible_scenarios(view, filter)
	view.listbox_rect = rectangle
	view.listbox_row_height = row_height
	view.listbox_first_offset = first_offset
	delete(view.listbox_rows)
	view.listbox_rows = make([dynamic]int, len(visible_rows), context.allocator)
	copy(view.listbox_rows[:], visible_rows[:])
	// The selection is an index into the rows this screen shows, so it is clamped
	// to the filtered list; scrolling then keeps it visible.
	selected := clamp(view.listbox_selected, 0, max(0, len(visible_rows) - 1))
	view.scenario_selected = selected
	// The list keeps its own scroll position (wheel, scroll bar); a selection made
	// from the keyboard scrolls it into view.
	first_row := view.listbox_first
	if view.listbox_follow {
		first_row = gui_listbox_keep_visible(first_row, selected, visible)
		view.listbox_follow = false
	}
	first_row = clamp(first_row, 0, max(0, len(visible_rows) - visible))
	view.listbox_first = first_row
	view.listbox_visible = visible
	for i in 0 ..< min(visible, len(visible_rows) - first_row) {
		row := &view.scenarios[visible_rows[first_row + i]]
		row_rectangle := rl.Rectangle{
			x = rectangle.x,
			y = rectangle.y + first_offset + f32(i) * row_height,
			width = rectangle.width,
			height = row_height,
		}
		// The selected row uses the orange ramp; every other row uses the white
		// fill with a grey outline, matching the reference list.
		style := GUI_LISTBOX_FONT_STYLE
		outline := rl.Color{}
		if first_row + i == selected {
			style = GUI_LISTBOX_SELECTED_FONT_STYLE
		} else if hovered, hovered_ok := gui_listbox_row_at_pointer(view); hovered_ok && hovered == first_row + i {
			outline = GUI_HOVER_OUTLINE
		}
		draw_gui_text(row_font, style, gui_display_text(row.name), row_rectangle, scale, rl.Vector2{}, Gui_Text_Vertical.Top, outline)
	}
	draw_gui_listbox_scrollbar(view, assets, rectangle, scale, len(visible_rows), visible, first_row)
}

// gui_visible_scenarios lists the installed rows a listbox shows, in order. The
// Beginner Scenarios screen filters to the installed beginner texts; every other
// screen shows the installed texts as they are.
gui_visible_scenarios :: proc(view: ^Gui_View, filter: Gui_Row_Filter, allocator := context.temp_allocator) -> [dynamic]int {
	rows := make([dynamic]int, 0, len(view.scenarios), allocator)
	for row, index in view.scenarios {
		switch filter {
		case .Beginner:
			if row.family != .Beginner { continue }
		case .Tutorial:
			if row.family != .Tutorial { continue }
		case .Freeplay:
			if row.family != .Freeplay { continue }
		case .All:
		}
		append(&rows, index)
	}
	return rows
}

// gui_scenario_text drops the leading control bytes some installed text files
// carry before the first printable character.
gui_scenario_text :: proc(text: string) -> string {
	for index in 0 ..< len(text) {
		if text[index] >= 0x20 && text[index] != 0x7f { return text[index:] }
	}
	return ""
}

// gui_select_scenario_row sets the listbox selection from the keyboard or a flag.
gui_select_scenario_row :: proc(view: ^Gui_View, index: int) {
	view.scenario_selected = index
	view.listbox_selected = index
	view.listbox_follow = true
}

// gui_selected_scenario is the row the current screen has highlighted, clamped to
// the rows that screen lists.
gui_selected_scenario :: proc(view: ^Gui_View) -> (^Gui_Scenario_Row, bool) {
	rows := gui_visible_scenarios(view, view.filter)
	if len(rows) == 0 { return nil, false }
	index := clamp(view.scenario_selected, 0, len(rows) - 1)
	return &view.scenarios[rows[index]], true
}

// gui_listbox_first_row is the scroll offset that keeps the selected row visible.
gui_listbox_first_row :: proc(selected, visible: int) -> int {
	return gui_listbox_keep_visible(0, selected, visible)
}

// gui_listbox_keep_visible moves the first shown row the least that brings the
// selected row into view.
gui_listbox_keep_visible :: proc(first, selected, visible: int) -> int {
	if visible <= 0 { return 0 }
	if selected < first { return max(0, selected) }
	if selected >= first + visible { return selected - visible + 1 }
	return first
}

// Rows one turn of the mouse wheel scrolls the list.
GUI_LISTBOX_WHEEL_ROWS :: 3

// gui_listbox_first_at is the first row for a scroll bar thumb dragged to `y`
// pixels below the top of a track `track_height` tall, the thumb `thumb` long
// and centred on the pointer.
gui_listbox_first_at :: proc(y, track_height, thumb: f32, rows, visible: int) -> int {
	travel := track_height - thumb
	if travel <= 0 || rows <= visible || visible <= 0 { return 0 }
	fraction := clamp((y - thumb / 2) / travel, 0, 1)
	return int(math.round(fraction * f32(rows - visible)))
}

// gui_listbox_scroll scrolls the list with the mouse wheel over it or by
// pressing and dragging on its scroll bar. It returns true while the scroll bar
// has the mouse, so that press and its release do nothing else.
gui_listbox_scroll :: proc(view: ^Gui_View, wheel: f32, press, down: bool) -> bool {
	rows := len(view.listbox_rows)
	visible := view.listbox_visible
	if !view.pointer_enabled || visible <= 0 || rows <= visible {
		view.listbox_dragging = false
		return false
	}
	pointer := view.pointer
	on_track := rl.CheckCollisionPointRec(pointer, view.listbox_track)
	if wheel != 0 && (on_track || rl.CheckCollisionPointRec(pointer, view.listbox_rect)) {
		step := wheel > 0 ? -GUI_LISTBOX_WHEEL_ROWS : GUI_LISTBOX_WHEEL_ROWS
		view.listbox_first = clamp(view.listbox_first + step, 0, rows - visible)
	}
	if press && on_track { view.listbox_dragging = true }
	if !view.listbox_dragging { return false }
	if !down {
		view.listbox_dragging = false
		return true
	}
	view.listbox_first = gui_listbox_first_at(pointer.y - view.listbox_track.y, view.listbox_track.height, view.listbox_thumb, rows, visible)
	return true
}

// gui_listbox_row_at_pointer resolves the hovered list row from the geometry the
// listbox drew this frame. The original fills the tooltip field for the hovered
// scenario, so captures without the pointer over a row show no tooltip text.
gui_listbox_row_at_pointer :: proc(view: ^Gui_View) -> (int, bool) {
	if len(view.listbox_rows) == 0 || view.listbox_row_height <= 0 { return 0, false }
	pointer := view.pointer
	if !view.pointer_enabled { return 0, false }
	box := view.listbox_rect
	if pointer.x < box.x || pointer.x >= box.x + box.width { return 0, false }
	offset := pointer.y - box.y - view.listbox_first_offset
	if offset < 0 { return 0, false }
	index := int(offset / view.listbox_row_height)
	if index < 0 || (view.listbox_visible > 0 && index >= view.listbox_visible) { return 0, false }
	// Rows count from the top of the list, not from the first row shown.
	index += view.listbox_first
	if index >= len(view.listbox_rows) { return 0, false }
	return index, true
}

// draw_gui_wrapped_text fills the runtime text fields (the briefing caption and
// the scenario tooltip) with wrapping, since their content comes from data
// rather than the declaration.
draw_gui_wrapped_text :: proc(field: ^Definition_Field, text: string, rectangle: rl.Rectangle, scale: f32) {
	if text == "" { return }
	font_name := gui_control_font_name(field)
	size := f32(gui_font_size(font_name)) * scale
	if size < 1 { return }
	spacing := size / 10
	line_height := size + spacing * 2
	max_lines := max(1, int((rectangle.height - 8 * scale) / line_height))
	left := f32(rectangle.x) + 6 * scale
	max_width := f32(rectangle.width) - 12 * scale
	if max_width <= 0 { return }

	words := make([dynamic][2]int, 0, 32, context.temp_allocator)
	word_start := 0
	for index := 0; index <= len(text); index += 1 {
		if index < len(text) && text[index] != ' ' { continue }
		if index > word_start { append(&words, [2]int{word_start, index}) }
		word_start = index + 1
	}

	line_starts := make([dynamic]int, 0, 8, context.temp_allocator)
	line_ends := make([dynamic]int, 0, 8, context.temp_allocator)
	line_first := 0
	line_last := 0
	line_width := f32(0)
	count := 0
	for word in words {
		width := rl.MeasureTextEx(rl.GetFontDefault(), strings.clone_to_cstring(text[word[0]:word[1]], context.temp_allocator), size, spacing).x
		gap := count > 0 ? spacing * 2 : f32(0)
		if count > 0 && line_width + gap + width > max_width {
			append(&line_starts, line_first)
			append(&line_ends, line_last)
			line_first = word[0]
			line_width = width
			count = 1
		} else {
			if count == 0 { line_first = word[0] }
			line_width += gap + width
			count += 1
		}
		line_last = word[1]
	}
	if count > 0 {
		append(&line_starts, line_first)
		append(&line_ends, line_last)
	}

	y := f32(rectangle.y) + 4 * scale
	_, outline := gui_text_colors(GUI_LISTBOX_FONT_STYLE)
	fill, _ := gui_text_colors(GUI_LISTBOX_FONT_STYLE)
	for line, i in line_starts {
		if i >= max_lines { break }
		if line_ends[i] <= line { continue }
		segment := text[line:line_ends[i]]
		x := left
		draw_gui_text_outline(segment, x, y, size, spacing, outline)
		rl.DrawTextEx(rl.GetFontDefault(), strings.clone_to_cstring(segment, context.temp_allocator), rl.Vector2{x, y}, size, spacing, fill)
		y += line_height
	}
}

// draw_gui_listbox_scrollbar draws the track and thumb that the original list
// draws beside the rows, with the thumb length following the visible fraction.
draw_gui_listbox_scrollbar :: proc(view: ^Gui_View, assets: ^Render_Assets, rectangle: rl.Rectangle, scale: f32, rows, visible, first_row: int) {
	track_index, track_ok := gui_graphic(view, assets, GUI_SCROLLBAR_LIBRARY, GUI_SCROLLBAR_TRACK_SPRITE, GUI_SCROLLBAR_STYLE)
	if !track_ok { return }
	track := &view.graphics[track_index]
	x := rectangle.x + rectangle.width + f32(GUI_SCROLLBAR_GAP) * scale
	y := rectangle.y
	draw_gui_graphic(track, x, y, scale)
	thumb_index, thumb_ok := gui_graphic(view, assets, GUI_SCROLLBAR_LIBRARY, GUI_SCROLLBAR_THUMB_SPRITE, GUI_SCROLLBAR_STYLE)
	if !thumb_ok { return }
	thumb := &view.graphics[thumb_index]
	// The thumb never exceeds the track and never shrinks below the grip art; it
	// travels with the first visible row.
	length := f32(thumb.height) * scale
	travel := f32(0)
	if rows > visible && visible > 0 {
		length = max(f32(thumb.height) * scale * f32(visible) / f32(rows), 8 * scale)
		track_length := f32(track.height) * scale - length
		travel = track_length * f32(first_row) / f32(max(1, rows - visible))
	}
	// The track takes presses and drags (gui_listbox_scroll).
	view.listbox_track = rl.Rectangle{x, y, f32(max(track.width, thumb.width)) * scale, f32(track.height) * scale}
	view.listbox_thumb = length
	y += travel
	rl.DrawTexturePro(
		thumb.texture,
		rl.Rectangle{0, 0, f32(thumb.texture.width), f32(thumb.texture.height)},
		rl.Rectangle{x, y, f32(thumb.texture.width) * scale, length},
		rl.Vector2{},
		0,
		rl.WHITE,
	)
}

draw_gui_control :: proc(view: ^Gui_View, assets: ^Render_Assets, field: ^Definition_Field, origin: rl.Vector2, scale: f32, palette_ordinal: int, style_override := "", filter := Gui_Row_Filter.All) {
	coordinate_at := 2
	remap_at := 6
	if field.key == "GUI_SLIDER" { coordinate_at = 1; remap_at = 5 }
	if len(field.args) < remap_at + 2 { return }
	x, x_ok := definition_integer(field.args[coordinate_at])
	y, y_ok := definition_integer(field.args[coordinate_at + 1])
	w, w_ok := definition_integer(field.args[coordinate_at + 2])
	h, h_ok := definition_integer(field.args[coordinate_at + 3])
	if !x_ok || !y_ok || !w_ok || !h_ok { view.unresolved += 1; return }
	rectangle := rl.Rectangle{origin.x + f32(x) * scale, origin.y + f32(y) * scale, f32(w) * scale, f32(h) * scale}
	graphics_style := field.args[remap_at]
	font_style := field.args[remap_at + 1]
	if style_override != "" { graphics_style = style_override }
	if field.key != "GUI_SLIDER" { draw_gui_layout(view, assets, field, rectangle, scale, graphics_style) }
	if field.key == "GUI_FIELD_CUSTOM" || field.key == "GUI_FIELD_CUSTOM_O" {
		// The campaign marker's rectangle is only an anchor: the original places it
		// on the mission the campaign has reached, which is runtime progress the
		// viewer does not derive. Drawing it at the anchor would invent a position.
		if len(field.args) >= 1 && entry_name_equal(field.args[0], "Campaign Icon") { return }
		// Compiled cursor hotspots own the mouse artwork, not a menu graphic.
		if len(field.args) >= 12 && !gui_control_is_cursor_hotspot(field) {
			sprite, ok := definition_integer(field.args[11])
			if ok {
				index, loaded := gui_graphic(view, assets, field.args[10], sprite, graphics_style)
				if loaded {
					// The full-board artwork is anchored at the declared origin (the
					// reference board sits at 167, not the 2 px-centre 169.5); smaller
					// custom fields centre their artwork in the rect.
					graphic := &view.graphics[index]
					if entry_name_equal(field.args[0], LOBBY_CHAT_BACK) && w == 0 && h == 0 {
						// The lobby's chat frame declares an empty rect at (190,325): its
						// 464x124 sprite drawn from that corner frames the chat input and
						// list below it (195..645, 323..441), while centred on it, as its
						// hotspot says, it would cut across the Viking [I].
						rl.DrawTextureEx(graphic.texture, rl.Vector2{rectangle.x, rectangle.y}, 0, scale, rl.WHITE)
					} else if graphic.width >= 400 && graphic.height >= 300 {
						draw_gui_graphic(graphic, rectangle.x, rectangle.y, scale)
					} else {
						draw_gui_graphic_fitted(graphic, rectangle, scale)
					}
				}
			}
		}
	} else if field.key == "GUI_PALETTEBUTTON" {
		// Campaign board artwork: one declared painting per segment. The active
		// segment is viewer inspection state, so only that painting is drawn.
		if palette_ordinal == view.campaign_segment {
			if library, sprite, ok := gui_palette_button(field); ok {
				fmt.printfln("SEGMENT ordinal=%d sprite=%d lib=%s", palette_ordinal, sprite, library)
				index, loaded := gui_graphic(view, assets, library, sprite, graphics_style)
				// Segment fragments are positioned on the board by their signed
				// hotspot, exactly like the custom-field title/board sprites.
				if loaded { draw_gui_graphic(&view.graphics[index], rectangle.x, rectangle.y, scale, true) }
			}
		}
	} else if field.key == "GUI_LISTBOX" {
		// The lobby's chat list is filled by the network chat, which this build has
		// not; the lobby draws its placeholder there (draw_lobby_rows).
		if len(field.args) > 0 && entry_name_equal(field.args[0], LOBBY_CHAT_LISTBOX) { return }
		draw_gui_listbox_rows(view, assets, field, rectangle, scale, filter)
	} else if field.key == "GUI_BITMAPBUTTON" || field.key == "GUI_BITMAPBUTTON_O" {
		if len(field.args) >= 11 {
			pointer := view.pointer
			if !view.pointer_enabled { pointer = rl.Vector2{-1, -1} }
			control_id, _ := gui_control_action_id(field)
			pressed_here := view.pointer_down && (view.press_id == 0 || view.press_id == control_id)
			state := gui_control_state_for_pointer(rectangle.x, rectangle.y, rectangle.width, rectangle.height, pointer.x, pointer.y, view.control_state, pressed_here)
			sprite, ok := gui_bitmap_button_sprite(field, state)
			if !ok { sprite, ok = definition_integer(field.args[10]) }
			if ok {
				library := ""
				for section in view.gui.definition.sections {
					if section.kind == "BOBMANAGER" {
						for item in section.fields {
							if item.key == "BOBMANAGER" && len(item.args) == 1 { library = item.args[0] }
						}
					}
				}
				index, loaded := gui_graphic(view, assets, library, sprite, graphics_style, state)
				// The ordinary button sprite is smaller than the declared rect while
				// the pressed sprite fills it, so centring the sprite in the rect keeps
				// every state on the same plaque (measured +5,+5 offsets otherwise).
				if loaded { draw_gui_graphic_fitted(&view.graphics[index], rectangle, scale) }
			}
		}
	}
	// The parchment panel shows the selected map's preview picture: the original
	// draws `data_m\<map>.pcx` (175x130) into the Map Pic rectangle.
	if len(field.args) > 0 && entry_name_equal(field.args[0], "Map Pic") {
		if row, has_row := gui_selected_scenario(view); has_row {
			if path, path_ok := gui_preview_path(view, assets, row); path_ok {
				if index, loaded := gui_map_preview(view, assets, path); loaded {
					preview := &view.previews[index]
					rl.DrawTextureEx(preview.texture, rl.Vector2{rectangle.x, rectangle.y}, 0, scale, rl.WHITE)
				}
			}
		}
	}
	// The Map Info field carries the selected map's name under the parchment.
	if len(field.args) > 0 && entry_name_equal(field.args[0], "Map Info") {
		if row, has_row := gui_selected_scenario(view); has_row {
			draw_gui_label_wrapped(gui_control_font_name(field), GUI_LISTBOX_FONT_STYLE, gui_display_text(row.name), rectangle, scale)
		}
	}
	// The runtime text fields (briefing caption, scenario tooltip) are filled by
	// the original from campaign/scenario data. The viewer has no campaign
	// progress, so it shows the selected installed scenario description.
	if len(view.scenarios) > 0 && len(field.args) > 0 && entry_name_equal(field.args[0], "Tooltip") {
		if index, ok := gui_listbox_row_at_pointer(view); ok {
			row := &view.scenarios[view.listbox_rows[index]]
			draw_gui_wrapped_text(field, gui_display_text(gui_scenario_text(row.description)), rectangle, scale)
		}
	}
	text_id, has_text := gui_display_text_id(field)
	if has_text && len(field.args) > 1 {
		text, text_found := language_table_entry(&view.language, text_id)
		if !text_found {
			view.unresolved += 1
			return
		}
		text_inset := 0
		if layout, found := find_gui_layout(&view.gui, field.args[1]); found {
			text_inset = gui_layout_text_inset(layout)
		}
		// Control labels are centred in their declared rectangle. The layout's
		// common text origin (a sprite-less BOB_UP_LEFT inset) encoded the original
		// FNT ascent, which raylib's font supplies differently, so it is not added.
		offset := rl.Vector2{}
		vertical := Gui_Text_Vertical.Centre
		_ = text_inset
		font_name := gui_control_font_name(field)
		// Every menu label reacts to the pointer: the outline turns red while the
		// fill stays white, the same treatment the list rows use.
		hover_outline := rl.Color{}
		if field.key == "GUI_BUTTON" && view.pointer_enabled {
			if view.pointer.x >= rectangle.x && view.pointer.x < rectangle.x + rectangle.width &&
			   view.pointer.y >= rectangle.y && view.pointer.y < rectangle.y + rectangle.height {
				hover_outline = GUI_HOVER_OUTLINE
			}
		}
		if outline, enabled := gui_text_outline_style(field); enabled {
			x, y, size, spacing := gui_text_placement(font_name, text, rectangle, scale, offset, vertical)
			if size >= 1 {
				_, outline_color := gui_text_colors(outline)
				if hover_outline.a != 0 { outline_color = hover_outline }
				draw_gui_text_outline(text, x, y, size, spacing, outline_color)
			}
		}
		draw_gui_text(font_name, font_style, text, rectangle, scale, offset, vertical, hover_outline)
	}
}

// gui_current_screen_name is the declared name of the screen the viewer shows.
gui_current_screen_name :: proc(view: ^Gui_View) -> (string, bool) {
	if view.selected < 0 || view.selected >= len(view.screens) { return "", false }
	return section_name(&view.gui.definition.sections[view.screens[view.selected]])
}

// gui_select_screen_name selects an active screen by declared name.
gui_select_screen_name :: proc(view: ^Gui_View, wanted: string) -> bool {
	for screen, index in view.screens {
		if screen < 0 || screen >= len(view.gui.definition.sections) { continue }
		name, found := section_name(&view.gui.definition.sections[screen])
		if !found { continue }
		if gui_name_key(name) == gui_name_key(wanted) {
			view.selected = index
			return true
		}
	}
	return false
}

// gui_menu_control_at is the topmost clickable control under the pointer, using the
// rectangles the controls declare.
gui_menu_control_at :: proc(view: ^Gui_View) -> (id: int, name: string, ok: bool) {
	if view.selected < 0 || view.selected >= len(view.screens) { return 0, "", false }
	section := &view.gui.definition.sections[view.screens[view.selected]]
	for index := len(section.fields) - 1; index >= 0; index -= 1 {
		field := &section.fields[index]
		if len(field.args) < 12 { continue }
		control_id, has_id := gui_control_action_id(field)
		if !has_id { continue }
		x, x_ok := definition_integer(field.args[2])
		y, y_ok := definition_integer(field.args[3])
		w, w_ok := definition_integer(field.args[4])
		h, h_ok := definition_integer(field.args[5])
		if !x_ok || !y_ok || !w_ok || !h_ok { continue }
		if view.pointer.x < f32(x) || view.pointer.x >= f32(x + w) { continue }
		if view.pointer.y < f32(y) || view.pointer.y >= f32(y + h) { continue }
		return control_id, field.args[0], true
	}
	return 0, "", false
}

// gui_menu_control_center is the declared centre of the control with an action id,
// used to place the pointer for scripted flow runs.
gui_menu_control_center :: proc(view: ^Gui_View, id: int) -> (rl.Vector2, bool) {
	if view.selected < 0 || view.selected >= len(view.screens) { return {}, false }
	section := &view.gui.definition.sections[view.screens[view.selected]]
	for index := len(section.fields) - 1; index >= 0; index -= 1 {
		field := &section.fields[index]
		if len(field.args) < 12 { continue }
		control_id, has_id := gui_control_action_id(field)
		if !has_id || control_id != id { continue }
		x, x_ok := definition_integer(field.args[2])
		y, y_ok := definition_integer(field.args[3])
		w, w_ok := definition_integer(field.args[4])
		h, h_ok := definition_integer(field.args[5])
		if !x_ok || !y_ok || !w_ok || !h_ok { continue }
		return rl.Vector2{f32(x) + f32(w) / 2, f32(y) + f32(h) / 2}, true
	}
	return {}, false
}

// gui_menu_update turns live mouse presses and Escape into menu transitions.
gui_menu_update :: proc(view: ^Gui_View) -> (Menu_Step, string) {
	if gui_listbox_scroll(view, rl.GetMouseWheelMove(), rl.IsMouseButtonPressed(.LEFT), rl.IsMouseButtonDown(.LEFT)) { return .None, "" }
	return gui_menu_input(view, rl.IsMouseButtonPressed(.LEFT), rl.IsMouseButtonReleased(.LEFT), rl.IsKeyPressed(.ESCAPE))
}

// gui_menu_input is the deterministic core of the flow: the action fires on
// release inside the control that was pressed, like the original menus. A press
// that started on one control and is released on another does nothing.
gui_menu_input :: proc(view: ^Gui_View, press, release, escape: bool) -> (Menu_Step, string) {
	screen, has_screen := gui_current_screen_name(view)
	if !has_screen { return .None, "" }
	if escape {
		step, next := menu_flow_apply(&view.menu_flow, .Back)
		return step, next
	}
	// A click inside the listbox selects the row under the pointer; the preview and
	// name follow the selection on the next frame.
	if release {
		if row, ok := gui_listbox_row_at_pointer(view); ok {
			// A single click selects; a second click on the same row within the
			// double-click window starts that mission. The screen declares no Start
			// control, so the list itself is the only way to begin.
			now := rl.GetTime()
			double_click := row == view.last_click_row && now - view.last_click_time <= GUI_DOUBLE_CLICK_SECONDS
			if double_click { view.menu_start_requested = true }
			view.last_click_row = row
			view.last_click_time = now
			view.scenario_selected = row
			view.listbox_selected = row
			return .None, screen
		}
	}
	control_id, control_name, over_control := gui_menu_control_at(view)
	if press && over_control {
		view.press_id = control_id
		view.press_screen = screen
	}
	if !release { return .None, "" }
	pressed_id := view.press_id
	pressed_screen := view.press_screen
	view.press_id = 0
	view.press_screen = ""
	if pressed_id == 0 || !over_control || control_id != pressed_id { return .None, "" }
	if !menu_screen_is(pressed_screen, screen) { return .None, "" }
	action := menu_action_for(screen, pressed_id)
	switch action {
	case .Quit:
		return .Quit, screen
	case .Start_Game:
		return .Start_Game, screen
	case .Ignored:
		view.menu_notice = fmt.aprintf("%s is not part of this build", control_name)
		view.menu_notice_until = rl.GetTime() + 2.5
		return .Ignored, screen
	case .None:
		return .None, screen
	case .Go_Singleplayer, .Go_Tutorial, .Go_Beginner, .Go_New_Scenario, .Go_Main, .Back:
		step, next := menu_flow_apply(&view.menu_flow, action)
		if step == .Moved { view.menu_notice = "" }
		return step, next
	}
	return .None, screen
}

draw_gui_view :: proc(view: ^Gui_View, assets: ^Render_Assets) {
	// Inspector chrome is for the inspection modes only; the game menus are shown
	// without hints or counters.
	if !view.focused {
		rl.DrawText("GUI INSPECTOR  [<-/-> screen, V Viking, S button state]", 24, 86, HUD_TEXT_SIZE, rl.RAYWHITE)
	}
	if view.error != .None {
		rl.DrawText(fmt.ctprintf("%s", render_error_text(view.error)), 24, 120, HUD_TEXT_SIZE, rl.ORANGE)
		return
	}
	if view.selected < 0 || view.selected >= len(view.screens) { return }
	section := &view.gui.definition.sections[view.screens[view.selected]]
	name, _ := section_name(section)
	width, height := 800, 600
	for field in section.fields {
		if field.key == "RESOLUTION" && len(field.args) == 2 {
			width, _ = definition_integer(field.args[0])
			height, _ = definition_integer(field.args[1])
		}
	}
	if !view.focused {
		rl.DrawText(fmt.ctprintf("%d/%d  %s  all screens  %dx%d  button state %d (%s)", view.selected + 1, len(view.screens), name, width, height, view.control_state, gui_bitmap_state_name(view.control_state)), 24, 116, HUD_TEXT_SIZE, rl.RAYWHITE)
	}
	if view.menu_notice != "" && rl.GetTime() < view.menu_notice_until {
		rl.DrawText(fmt.ctprintf("%s", view.menu_notice), 24, 136, HUD_TEXT_SIZE, rl.ORANGE)
	}
	if len(view.screens) < len(GUI_FOCUSED_SCREEN_NAMES) {
		rl.DrawText(fmt.ctprintf("Focused menus incomplete: %d of %d declared screens resolved", len(view.screens), len(GUI_FOCUSED_SCREEN_NAMES)), 24, 136, HUD_TEXT_SIZE, rl.ORANGE)
	}
	// The game presentation fills the window at its own 4:3 aspect; the inspector
	// keeps room for its chrome. Bars appear only when the window aspect differs.
	chrome := !view.focused
	side_inset: i32 = chrome ? 20 : 0
	top_inset: i32 = chrome ? 148 : 0
	bottom_inset: i32 = chrome ? 22 : 0
	available_width := f32(rl.GetScreenWidth() - side_inset * 2)
	available_height := f32(rl.GetScreenHeight() - top_inset - bottom_inset)
	scale := min(available_width / f32(width), available_height / f32(height))
	if chrome && scale > 1.5 { scale = 1.5 }
	origin := rl.Vector2{
		f32(side_inset) + (available_width - f32(width) * scale) / 2,
		f32(top_inset) + (available_height - f32(height) * scale) / 2,
	}
	if view.layer_width != width || view.layer_height != height || view.layer.id == 0 {
		if view.layer.id != 0 { rl.UnloadRenderTexture(view.layer) }
		view.layer = rl.LoadRenderTexture(i32(width), i32(height))
		view.layer_width, view.layer_height = width, height
		rl.SetTextureFilter(view.layer.texture, .BILINEAR)
	}
	view.unresolved = 0
	// Listbox geometry is per frame: a screen without a listbox must not resolve
	// tooltips against rows recorded while another screen was drawn.
	delete(view.listbox_rows)
	view.listbox_rows = nil
	view.listbox_rect = rl.Rectangle{}
	view.listbox_track = rl.Rectangle{}
	view.listbox_visible = 0
	view.listbox_row_height = 0
	view.listbox_first_offset = 0
	if !view.pointer_fixed {
		pointer := rl.GetMousePosition()
		// Controls are composed in layer space, so hover needs the pointer mapped
		// through the same viewport transform.
		view.pointer = rl.Vector2{(pointer.x - origin.x) / scale, (pointer.y - origin.y) / scale}
	}
	common_menu_background := false
	rl.BeginTextureMode(view.layer)
	rl.ClearBackground(rl.BLANK)
	for &field in section.fields {
		if field.key == "BACKGROUND" && len(field.args) == 1 {
			common_menu_background = entry_name_equal(field.args[0], GUI_MENU_BACKGROUND_PATH)
			index, ok := gui_background(view, assets, field.args[0])
			if !ok {
				view.unresolved += 1
				continue
			}
			background := &view.backgrounds[index]
			source := rl.Rectangle{0, 0, f32(background.texture.width), f32(background.texture.height)}
			destination := rl.Rectangle{0, 0, f32(width), f32(height)}
			rl.DrawTexturePro(background.texture, source, destination, rl.Vector2{}, 0, rl.WHITE)
		}
	}
	// The common Viking is a background layer. MainMenu bitmap-button controls
	// occupy the shield ornament positions and must be composed on top of it.
	if common_menu_background { draw_gui_viking(view, assets, rl.Vector2{}, width, height, 1) }
	// Full-board artwork shares the palette that the screen's segment buttons
	// declare; drawing it through the field's own style would recolour the
	// authored parchment.
	board_style := ""
	for &field in section.fields {
		if field.key == "GUI_PALETTEBUTTON" && len(field.args) > 6 { board_style = field.args[6]; break }
	}
	for &field in section.fields {
		if gui_custom_field_is_board(view, assets, &field) {
			draw_gui_control(view, assets, &field, rl.Vector2{}, 1, -1, board_style)
		}
	}
	filter := gui_screen_row_filter(name)
	lobby_screen := menu_screen_is(name, MENU_LOBBY_SCREEN)
	if lobby_screen { filter = view.lobby_filter }
	view.filter = filter
	view.screen_width = width
	view.screen_height = height
	palette_ordinal := 0
	for &field in section.fields {
		if gui_custom_field_is_board(view, assets, &field) { continue }
		if field.key == "GUI_PALETTEBUTTON" {
			if is_gui_control(field.key) { draw_gui_control(view, assets, &field, rl.Vector2{}, 1, palette_ordinal) }
			palette_ordinal += 1
			continue
		}
		if is_gui_control(field.key) { draw_gui_control(view, assets, &field, rl.Vector2{}, 1, -1, "", filter) }
	}
	view.campaign_button_count = palette_ordinal
	if lobby_screen && view.lobby != nil && view.lobby.active { draw_lobby_rows(view, assets, view.lobby) }
	// raylib batches its geometry; without this flush the composed screen would still be
	// queued when the layer is unbound and its blit would draw an empty texture.
	rlgl.DrawRenderBatchActive()
	rl.EndTextureMode()
	resume_frame_target()
	// Composed at the declared 800x600 resolution and blitted once, so pixels
	// land like the original display path instead of being re-rasterised at the
	// window's fractional scale.
	source := rl.Rectangle{0, 0, f32(width), -f32(height)}
	destination := rl.Rectangle{origin.x, origin.y, f32(width) * scale, f32(height) * scale}
	rl.DrawTexturePro(view.layer.texture, source, destination, rl.Vector2{}, 0, rl.WHITE)
	if !view.focused {
		if view.unresolved > 0 {
			rl.DrawText(fmt.ctprintf("Unresolved original GUI references: %d", view.unresolved), 24, rl.GetScreenHeight() - 34, HUD_TEXT_SIZE, rl.ORANGE)
		} else {
			rl.DrawText(fmt.ctprintf("Original layout/font/palette/text references resolved; %s", view.language_path), 24, rl.GetScreenHeight() - 34, HUD_TEXT_SIZE, rl.LIGHTGRAY)
		}
	}
}
