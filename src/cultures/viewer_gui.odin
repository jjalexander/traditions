package cultures

import "core:fmt"
import rl "vendor:raylib"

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

Gui_Font_Style :: struct {
	font: string,
	style: string,
	glyphs: Bmd_Textures,
	line_height: int,
	valid: bool,
}

GUI_ANIMATION_FRAME_SECONDS :: ANIMATION_FRAME_SECONDS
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
	screen:       string,
}

Gui_View :: struct {
	gui: Gui,
	language: Language_Table,
	language_path: string,
	has_language: bool,
	screens: [dynamic]int,
	selected: int,
	libraries: [dynamic]Named_Bmd,
	fonts: [dynamic]Named_Fnt,
	palettes: [dynamic]Gui_Palette,
	active_palette: [256]Rgb,
	has_active_palette: bool,
	backgrounds: [dynamic]Gui_Background,
	graphics: [dynamic]Gui_Graphic,
	font_styles: [dynamic]Gui_Font_Style,
	error: Render_Error,
	unresolved: int,
	viking_kind: int,
	viking_frame: int,
	viking_next_frame: f64,
	// Bitmap-button artwork state. A forced value above zero overrides pointer
	// hover for inspection; zero means "normal unless the pointer is inside the
	// control", and pointer_enabled keeps deterministic captures normal.
	control_state: int,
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
	view.libraries = make([dynamic]Named_Bmd, allocator)
	view.fonts = make([dynamic]Named_Fnt, allocator)
	view.palettes = make([dynamic]Gui_Palette, allocator)
	view.backgrounds = make([dynamic]Gui_Background, allocator)
	view.graphics = make([dynamic]Gui_Graphic, allocator)
	view.font_styles = make([dynamic]Gui_Font_Style, allocator)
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
		if section.kind == "GUI_SCREEN" { append(&view.screens, i) }
	}
	return view
}

destroy_gui_view :: proc(view: ^Gui_View) {
	if view.layer.id != 0 {
		rl.UnloadRenderTexture(view.layer)
		view.layer = rl.RenderTexture{}
		view.layer_width, view.layer_height = 0, 0
	}
	for &style in view.font_styles { destroy_bmd_textures(&style.glyphs) }
	delete(view.font_styles)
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
	if view.has_language { destroy_language_table(&view.language) }
	destroy_gui(&view.gui)
	view^ = Gui_View{}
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

gui_named_font :: proc(view: ^Gui_View, path: string) -> (^Fnt_File, bool) {
	for &named in view.fonts {
		if entry_name_equal(named.name, path) { return &named.font, true }
	}
	return nil, false
}

gui_font_style :: proc(view: ^Gui_View, assets: ^Render_Assets, font_path, style: string) -> (int, bool) {
	for cached, i in view.font_styles {
		if entry_name_equal(cached.font, font_path) && entry_name_equal(cached.style, style) {
			if !cached.valid { view.unresolved += 1 }
			return i, cached.valid
		}
	}
	entry := Gui_Font_Style{font = font_path, style = style}
	append(&view.font_styles, entry)
	result := len(view.font_styles) - 1
	font, exists := gui_named_font(view, font_path)
	if !exists {
		found, error := find_gui_fnt(&assets.data, &view.fonts, font_path)
		if !found || error != .None { view.unresolved += 1; return result, false }
		font, _ = gui_named_font(view, font_path)
	}
	palette_index, palette_found := gui_cached_palette(view, assets, style)
	if !palette_found { view.unresolved += 1; return result, false }
	glyphs := Bmd_Textures{
		textures = make([dynamic]rl.Texture, len(font.glyphs)),
		hotspots = make([dynamic]Terrain_Point, len(font.glyphs)),
		widths = make([dynamic]int, len(font.glyphs)),
		heights = make([dynamic]int, len(font.glyphs)),
	}
	for &glyph, i in font.glyphs {
		glyphs.textures[i] = upload_palette_pixels(glyph.width, glyph.height, glyph.pixels, &view.palettes[palette_index])
		glyphs.hotspots[i] = Terrain_Point{int(glyph.hotspot_x), int(glyph.hotspot_y)}
		glyphs.widths[i] = glyph.width
		glyphs.heights[i] = glyph.height
	}
	view.font_styles[result].glyphs = glyphs
	view.font_styles[result].line_height = font.line_height
	view.font_styles[result].valid = true
	return result, true
}

draw_gui_text :: proc(style: ^Gui_Font_Style, text: string, rectangle: rl.Rectangle, scale: f32, offset := rl.Vector2{}) {
	width := gui_font_text_width(style.glyphs.widths[:], text)
	x := f32(rectangle.x) + (f32(rectangle.width) - f32(width) * scale) / 2 + offset.x * scale
	// FNT hotspot_y is the glyph's offset below the common text origin, not
	// an ascent subtracted from a baseline. Original font20 M (height 26,
	// Y=13) and n (height 13, Y=24) consequently share nearly the same bottom.
	// The original GUI wrapper receives the common text origin directly; it
	// does not centre the font vertically within the control rectangle.
	text_origin := rectangle.y + offset.y * scale
	for i in 0 ..< len(text) {
		value := text[i]
		advance := gui_font_advance(style.glyphs.widths[:], value)
		// Whitespace borrows glyph slot 0x49 for its advance but does not draw
		// that glyph. Other source bytes use their normal FNT slot directly.
		if value == ' ' || value == '\t' {
			x += f32(advance) * scale
			continue
		}
		slot := gui_text_glyph_slot(value)
		if slot >= 0 && slot < len(style.glyphs.textures) {
			texture := style.glyphs.textures[slot]
			if texture.id != 0 {
				hotspot := style.glyphs.hotspots[slot]
				rl.DrawTextureEx(texture, rl.Vector2{x + f32(hotspot.x) * scale, text_origin + f32(hotspot.y) * scale}, 0, scale, rl.WHITE)
			}
		}
		x += f32(advance) * scale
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

draw_gui_control :: proc(view: ^Gui_View, assets: ^Render_Assets, field: ^Definition_Field, origin: rl.Vector2, scale: f32) {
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
	if field.key != "GUI_SLIDER" { draw_gui_layout(view, assets, field, rectangle, scale, graphics_style) }
	if field.key == "GUI_FIELD_CUSTOM" || field.key == "GUI_FIELD_CUSTOM_O" {
		// Compiled cursor hotspots own the mouse artwork, not a menu graphic.
		if len(field.args) >= 12 && !gui_control_is_cursor_hotspot(field) {
			sprite, ok := definition_integer(field.args[11])
			if ok {
				index, loaded := gui_graphic(view, assets, field.args[10], sprite, graphics_style)
				if loaded {
					draw_gui_graphic(&view.graphics[index], rectangle.x + rectangle.width / 2, rectangle.y + rectangle.height / 2, scale, true)
				}
			}
		}
	} else if field.key == "GUI_BITMAPBUTTON" || field.key == "GUI_BITMAPBUTTON_O" {
		if len(field.args) >= 11 {
			pointer := view.pointer
			if !view.pointer_enabled { pointer = rl.Vector2{-1, -1} }
			state := gui_control_state_for_pointer(rectangle.x, rectangle.y, rectangle.width, rectangle.height, pointer.x, pointer.y, view.control_state, view.pointer_down)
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
				if loaded { draw_gui_graphic(&view.graphics[index], rectangle.x, rectangle.y, scale) }
			}
		}
	}
	text_id, has_text := gui_display_text_id(field)
	if has_text && len(field.args) > 1 {
		text, text_found := language_table_entry(&view.language, text_id)
		if !text_found {
			view.unresolved += 1
			return
		}
		layout, found := find_gui_layout(&view.gui, field.args[1])
		if found {
			text_inset := gui_layout_text_inset(layout)
			style_index, ok := gui_font_style(view, assets, layout.font, font_style)
			if ok {
				if outline, enabled := gui_text_outline_style(field); enabled {
					outline_index, outline_ok := gui_font_style(view, assets, layout.font, outline)
					if outline_ok {
						for pass in 0 ..< 4 {
							x, y, _ := gui_text_outline_offset(pass)
							draw_gui_text(&view.font_styles[outline_index], text, rectangle, scale, rl.Vector2{f32(x), f32(y + text_inset)})
						}
					}
				}
				draw_gui_text(&view.font_styles[style_index], text, rectangle, scale, rl.Vector2{0, f32(text_inset)})
			}
		}
	}
}

draw_gui_view :: proc(view: ^Gui_View, assets: ^Render_Assets) {
	rl.DrawText("GUI INSPECTOR  [<-/-> screen, V Viking, S button state]", 24, 86, HUD_TEXT_SIZE, rl.RAYWHITE)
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
	rl.DrawText(fmt.ctprintf("%d/%d  %s  %dx%d  button state %d (%s)", view.selected + 1, len(view.screens), name, width, height, view.control_state, gui_bitmap_state_name(view.control_state)), 24, 116, HUD_TEXT_SIZE, rl.RAYWHITE)
	available_width := rl.GetScreenWidth() - 40
	available_height := rl.GetScreenHeight() - 170
	scale := min(f32(available_width) / f32(width), f32(available_height) / f32(height))
	if scale > 1.5 { scale = 1.5 }
	origin := rl.Vector2{(f32(rl.GetScreenWidth()) - f32(width) * scale) / 2, 148 + (f32(available_height) - f32(height) * scale) / 2}
	if view.layer_width != width || view.layer_height != height || view.layer.id == 0 {
		if view.layer.id != 0 { rl.UnloadRenderTexture(view.layer) }
		view.layer = rl.LoadRenderTexture(i32(width), i32(height))
		view.layer_width, view.layer_height = width, height
		rl.SetTextureFilter(view.layer.texture, .BILINEAR)
	}
	view.unresolved = 0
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
	for &field in section.fields {
		if is_gui_control(field.key) { draw_gui_control(view, assets, &field, rl.Vector2{}, 1) }
	}
	rl.EndTextureMode()
	// Composed at the declared 800x600 resolution and blitted once, so pixels
	// land like the original display path instead of being re-rasterised at the
	// window's fractional scale.
	source := rl.Rectangle{0, 0, f32(width), -f32(height)}
	destination := rl.Rectangle{origin.x, origin.y, f32(width) * scale, f32(height) * scale}
	rl.DrawTexturePro(view.layer.texture, source, destination, rl.Vector2{}, 0, rl.WHITE)
	if view.unresolved > 0 {
		rl.DrawText(fmt.ctprintf("Unresolved original GUI references: %d", view.unresolved), 24, rl.GetScreenHeight() - 34, HUD_TEXT_SIZE, rl.ORANGE)
	} else {
		rl.DrawText(fmt.ctprintf("Original layout/font/palette/text references resolved; %s", view.language_path), 24, rl.GetScreenHeight() - 34, HUD_TEXT_SIZE, rl.LIGHTGRAY)
	}
}
