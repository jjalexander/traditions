package cultures

import rl "vendor:raylib"

// The original's in-game interface does not come from data/gui (gui.cif and its
// layouts serve only the front-end menus). Every in-game window is one whole
// sprite of data_v\gg_menu\bobs\vg_gui_icons.bmd, its buttons are sprites of the
// same library with a drop shadow from vg_gui_icons_masked.bmd at the same index,
// and its text uses the data_v\gg_menu fonts coloured through 256-entry ramps
// (Cultures.exe loads them at 0x4472ce-0x44735a; the GUI manager's draw methods
// are at 0x4478fc and 0x44791c). Pixels resolve through the system palette
// data_v\gg_system\palette.pcx with index 0 transparent, as every sprite here.
//
// Windows are laid out in the original's own pixels and drawn in window space at
// a whole-number scale (ingame_gui_scale): the original draws them 1:1 at the
// screen's corners whatever its resolution.

INGAME_ICONS_PATH :: "data_v/gg_menu/bobs/vg_gui_icons.bmd"
INGAME_SHADOWS_PATH :: "data_v/gg_menu/bobs/vg_gui_icons_masked.bmd"
INGAME_COLORBAR_PATH :: "data_v/gg_menu/bitmaps/colorbar_00.pcx"
INGAME_DARK_PATH :: "data_v/gg_menu/bitmaps/background_00_dark.pcx"
INGAME_BRIGHT_PATH :: "data_v/gg_menu/bitmaps/background_00_bright.pcx"
INGAME_TEXTS_PATH :: "data_v/gg_text/ongame_misc_eng.sal"
INGAME_TEXTS_2_PATH :: "data_v/gg_text/ongame_misc_2_eng.sal"

// Ingame_Text_Library names the text tables GetText (0x472c93) reads: lib 0 is
// ONGAME_MISC, lib 1 ONGAME_MISC_2.
Ingame_Text_Library :: enum {
	Misc,
	Misc_2,
}

// INGAME_MASTER_BAR_INDEX is the system palette entry nearest (0, 200, 0), the
// colour a master's education bar is filled with (0x463275, 0x463906).
INGAME_MASTER_BAR_INDEX :: 235
// Outline colour of the list row under the pointer: the entry nearest
// (120, 120, 120) (0x463275; a selected row would take white, entry 48).
INGAME_HOVER_OUTLINE_INDEX :: 56

Ingame_Font :: enum {
	Small,  // Font00_7: every label of the settler window and the trade list
	Medium, // Font00_10
}

INGAME_FONT_PATHS := [Ingame_Font]string{
	.Small  = "data_v/gg_menu/fonts/font00_7.fnt",
	.Medium = "data_v/gg_menu/fonts/font00_10.fnt",
}

// Ingame_Ramp names the colour ramps of the GUI text styles (style table at
// 0x4b2528): style 1 is white (weiss.pcx), style 3 grey for a frozen need
// (darkgrey.pcx) and style 4 gold for the current trade (grey.pcx, which holds a
// gold ramp despite its name).
Ingame_Ramp :: enum {
	White,
	Gold,
	Dim,
}

INGAME_RAMP_PATHS := [Ingame_Ramp]string{
	.White = "data_v/gg_menu/palettes/weiss.pcx",
	.Gold  = "data_v/gg_menu/palettes/grey.pcx",
	.Dim   = "data_v/gg_menu/palettes/darkgrey.pcx",
}

// Styles 1-5 draw their text 3 pixels above the point they are given.
INGAME_TEXT_OFFSET_Y :: -3
// The fonts' space glyph is empty; a space advances as wide as 'i' does.
INGAME_SPACE_SLOT :: 0x49

// Ingame_Button_Kind is the remap family a button's coin is drawn with
// (0x448212): plain palette, or gui_buttons_red/yellow/small/green with their
// _mouseover and _clicked variants for the pointer states.
Ingame_Button_Kind :: enum {
	Plain,
	Red,
	Yellow,
	Small,
	Green,
}

Ingame_Button_State :: enum {
	Normal,
	Hover,
	Pressed,
}

Ingame_Sprite_Key :: struct {
	sprite: int,
	remap:  int, // index into the CDF remap tables; -1 for the plain palette
	shadow: bool,
	// A faction colour's sign table (faction_sign_colours), stored as colour + 2
	// so that 0 means none and 1 the white of no faction.
	faction: int,
}

Ingame_Texture :: struct {
	texture:              rl.Texture,
	hotspot_x, hotspot_y: int,
	width, height:        int,
}

Ingame_Glyph_Key :: struct {
	font: Ingame_Font,
	ramp: Ingame_Ramp,
	slot: int,
}

Ingame_Gui :: struct {
	loaded, failed: bool,
	icons:          Bmd_File,
	shadows:        Bmd_File,
	textures:       map[Ingame_Sprite_Key]Ingame_Texture,
	fonts:          [Ingame_Font]Fnt_File,
	// ramp_colors[ramp][v] is the colour of a glyph pixel of value v in that ramp.
	ramp_colors:    [Ingame_Ramp][256]rl.Color,
	glyphs:         map[Ingame_Glyph_Key]rl.Texture,
	// colorbar_00.pcx: its pixel value is its column, so its palette is the bar's
	// left-to-right gradient (0x4477f0 picks colour min(255, column share * 255)).
	bar_colors:     [256]rl.Color,
	dark, bright:   rl.Texture,
	texts:          [Ingame_Text_Library]Language_Table,
	palette:        [256]rl.Color,
}

// ensure_ingame_gui loads the in-game GUI art once; it reports whether it is usable.
ensure_ingame_gui :: proc(gui: ^Ingame_Gui, assets: ^Render_Assets) -> bool {
	if gui.loaded { return true }
	if gui.failed { return false }
	gui.failed = true
	icons_bytes, icons_found := render_asset_bytes(assets, INGAME_ICONS_PATH)
	shadow_bytes, shadow_found := render_asset_bytes(assets, INGAME_SHADOWS_PATH)
	if !icons_found || !shadow_found { return false }
	icons, icons_error := parse_bmd(icons_bytes)
	if icons_error != .None { return false }
	shadows, shadow_error := parse_bmd(shadow_bytes)
	if shadow_error != .None { destroy_bmd(&icons); return false }
	gui.icons, gui.shadows = icons, shadows
	for path, font in INGAME_FONT_PATHS {
		bytes, found := render_asset_bytes(assets, path)
		if !found { destroy_ingame_gui(gui); gui.failed = true; return false }
		parsed, error := parse_fnt(bytes)
		if error != .None { destroy_ingame_gui(gui); gui.failed = true; return false }
		gui.fonts[font] = parsed
	}
	for rgb, i in assets.identity_palette { gui.palette[i] = rl.Color{rgb.r, rgb.g, rgb.b, 255} }
	for path, ramp in INGAME_RAMP_PATHS {
		palette, ok := ingame_pcx_palette(assets, path)
		if !ok { destroy_ingame_gui(gui); gui.failed = true; return false }
		for value in 0 ..< 256 {
			gui.ramp_colors[ramp][value] = gui.palette[ingame_nearest_index(&assets.identity_palette, palette[value])]
		}
	}
	bar, bar_ok := ingame_pcx_palette(assets, INGAME_COLORBAR_PATH)
	if !bar_ok { destroy_ingame_gui(gui); gui.failed = true; return false }
	for rgb, i in bar { gui.bar_colors[i] = rl.Color{rgb.r, rgb.g, rgb.b, 255} }
	for path, i in ([2]string{INGAME_DARK_PATH, INGAME_BRIGHT_PATH}) {
		texture, error := load_pcx_texture(assets, path)
		if error != .None { destroy_ingame_gui(gui); gui.failed = true; return false }
		rl.SetTextureWrap(texture, .REPEAT)
		if i == 0 { gui.dark = texture } else { gui.bright = texture }
	}
	for path, library in ([Ingame_Text_Library]string{.Misc = INGAME_TEXTS_PATH, .Misc_2 = INGAME_TEXTS_2_PATH}) {
		bytes, found := render_asset_bytes(assets, path)
		if !found { destroy_ingame_gui(gui); gui.failed = true; return false }
		table, error := parse_language_table(bytes)
		if error != .None { destroy_ingame_gui(gui); gui.failed = true; return false }
		gui.texts[library] = table
	}
	gui.loaded = true
	gui.failed = false
	return true
}

// ingame_nearest_index is the system palette entry the GUI draws a ramp colour
// with: the weighted nearest colour of 0x483a30, (29|dR|)^2 + (65|dG|)^2 +
// (15|dB|)^2, the first minimum winning. A text style colours a glyph pixel of
// value v with palette[nearest(ramp[v])] (0x44760e, 0x483f20), not with the
// ramp colour itself: the gold ramp lands on two alternating palette families.
ingame_nearest_index :: proc(palette: ^[256]Rgb, colour: Rgb) -> int {
	best, best_distance := 0, max(int)
	for entry, i in palette {
		dr := 29 * abs(int(entry.r) - int(colour.r))
		dg := 65 * abs(int(entry.g) - int(colour.g))
		db := 15 * abs(int(entry.b) - int(colour.b))
		distance := dr * dr + dg * dg + db * db
		if distance < best_distance { best, best_distance = i, distance }
		if distance == 0 { break }
	}
	return best
}

// ingame_text returns a text of the in-game tables without its line ending.
ingame_text :: proc(gui: ^Ingame_Gui, library: Ingame_Text_Library, id: int) -> string {
	text, found := language_table_entry(&gui.texts[library], id)
	if !found { return "" }
	for len(text) > 0 && (text[len(text) - 1] == '\n' || text[len(text) - 1] == '\r') { text = text[:len(text) - 1] }
	return text
}

@(private = "file")
ingame_pcx_palette :: proc(assets: ^Render_Assets, path: string) -> (palette: [256]Rgb, ok: bool) {
	bytes, found := render_asset_bytes(assets, path)
	if !found { return }
	image, error := parse_pcx(bytes, context.temp_allocator)
	if error != .None { return }
	palette = image.palette
	destroy_pcx(&image, context.temp_allocator)
	return palette, true
}

destroy_ingame_gui :: proc(gui: ^Ingame_Gui) {
	for _, &entry in gui.textures { unload_texture(&entry.texture) }
	delete(gui.textures)
	for _, &texture in gui.glyphs { unload_texture(&texture) }
	delete(gui.glyphs)
	unload_texture(&gui.dark)
	unload_texture(&gui.bright)
	for &table in gui.texts { destroy_language_table(&table) }
	for &font in gui.fonts { destroy_fnt(&font) }
	destroy_bmd(&gui.icons)
	destroy_bmd(&gui.shadows)
	gui^ = Ingame_Gui{}
}

// ingame_gui_scale is the whole-number scale the in-game windows are drawn at:
// 1 up to a 1080-row window, as the original draws them at any resolution, and
// larger only on taller windows so they keep their proportion there.
ingame_gui_scale :: proc(window_height: i32) -> i32 {
	return max(1, window_height / 1080)
}

// ingame_button_remap names a button's remap table for its kind and state.
ingame_button_remap :: proc(kind: Ingame_Button_Kind, state: Ingame_Button_State) -> string {
	BASES := [Ingame_Button_Kind]string{.Plain = "", .Red = "gui_buttons_red", .Yellow = "gui_buttons_yellow", .Small = "gui_buttons_small", .Green = "gui_buttons_green"}
	SUFFIXES := [Ingame_Button_State]string{.Normal = "", .Hover = "_mouseover", .Pressed = "_clicked"}
	if kind == .Plain { return "" }
	return concatenate_temp(BASES[kind], SUFFIXES[state])
}

@(private = "file")
concatenate_temp :: proc(a, b: string) -> string {
	buffer := make([]u8, len(a) + len(b), context.temp_allocator)
	copy(buffer, a)
	copy(buffer[len(a):], b)
	return string(buffer)
}

// ingame_sprite returns the texture of a library sprite with the given remap,
// uploading it on first use. A remap name the installation does not declare
// falls back to the plain palette.
ingame_sprite :: proc(gui: ^Ingame_Gui, assets: ^Render_Assets, sprite: int, remap_name := "", shadow := false) -> (^Ingame_Texture, bool) {
	remap := -1
	if remap_name != "" {
		if index, found := find_base_remap(&assets.remaps, remap_name); found { remap = index }
	}
	return ingame_sprite_keyed(gui, assets, Ingame_Sprite_Key{sprite = sprite, remap = remap, shadow = shadow})
}

// ingame_faction_sprite is a sprite in a faction colour's sign table, or the
// white of no faction for NO_FACTION_COLOUR (faction_colours.odin): the
// player-coloured hearts.
ingame_faction_sprite :: proc(gui: ^Ingame_Gui, assets: ^Render_Assets, sprite, colour: int) -> (^Ingame_Texture, bool) {
	faction := colour == NO_FACTION_COLOUR ? 1 : faction_colour_index(colour) + 2
	return ingame_sprite_keyed(gui, assets, Ingame_Sprite_Key{sprite = sprite, remap = -1, faction = faction})
}

@(private = "file")
ingame_sprite_keyed :: proc(gui: ^Ingame_Gui, assets: ^Render_Assets, key: Ingame_Sprite_Key) -> (^Ingame_Texture, bool) {
	library := key.shadow ? &gui.shadows : &gui.icons
	if key.sprite < 0 || key.sprite >= len(library.sprites) { return nil, false }
	if entry, cached := &gui.textures[key]; cached { return entry, entry.texture.id != 0 }
	source := &library.sprites[key.sprite]
	texture: rl.Texture
	if key.faction > 0 {
		colours, found := faction_sign_colours(&assets.remaps, key.faction == 1 ? NO_FACTION_COLOUR : key.faction - 2)
		if found { texture = upload_sprite(source, &assets.remaps, &assets.identity_palette, "", key.shadow, context.temp_allocator, &colours) }
	} else {
		name := key.remap >= 0 ? assets.remaps.tables[key.remap].name : ""
		texture = upload_sprite(source, &assets.remaps, &assets.identity_palette, name, key.shadow)
	}
	if texture.id != 0 { rl.SetTextureFilter(texture, .POINT) }
	gui.textures[key] = Ingame_Texture{
		texture = texture, hotspot_x = int(source.hotspot_x), hotspot_y = int(source.hotspot_y),
		width = source.width, height = source.height,
	}
	entry := &gui.textures[key]
	return entry, texture.id != 0
}

// draw_ingame_sprite draws a sprite at panel point x, y: like every BMD sprite it
// lands at the point plus its signed hotspot (0x48d180).
draw_ingame_sprite :: proc(gui: ^Ingame_Gui, assets: ^Render_Assets, sprite: int, origin: rl.Vector2, x, y: int, scale: i32, remap_name := "", shadow := false) {
	entry, ok := ingame_sprite(gui, assets, sprite, remap_name, shadow)
	if !ok { return }
	draw_ingame_entry(entry, origin, x, y, scale)
}

// draw_ingame_faction_sprite draws a sprite in a faction colour, like
// draw_ingame_sprite.
draw_ingame_faction_sprite :: proc(gui: ^Ingame_Gui, assets: ^Render_Assets, sprite: int, origin: rl.Vector2, x, y: int, scale: i32, colour: int) {
	entry, ok := ingame_faction_sprite(gui, assets, sprite, colour)
	if !ok { return }
	draw_ingame_entry(entry, origin, x, y, scale)
}

@(private = "file")
draw_ingame_entry :: proc(entry: ^Ingame_Texture, origin: rl.Vector2, x, y: int, scale: i32) {
	s := f32(scale)
	position := rl.Vector2{origin.x + f32(x + entry.hotspot_x) * s, origin.y + f32(y + entry.hotspot_y) * s}
	rl.DrawTextureEx(entry.texture, position, 0, s, rl.WHITE)
}

// draw_ingame_button draws a button sprite centred in its rectangle (x, y, w, h),
// first its shadow from the masked library, then the icon in its kind's remap
// for the pointer state (0x4482bd). Both are clipped to the button's rectangle.
draw_ingame_button :: proc(gui: ^Ingame_Gui, assets: ^Render_Assets, sprite: int, origin: rl.Vector2, x, y, w, h: int, scale: i32, kind: Ingame_Button_Kind, state: Ingame_Button_State) {
	s := f32(scale)
	rl.BeginScissorMode(i32(origin.x + f32(x) * s), i32(origin.y + f32(y) * s), i32(f32(w) * s), i32(f32(h) * s))
	defer rl.EndScissorMode()
	cx, cy := x + w / 2, y + h / 2
	draw_ingame_sprite(gui, assets, sprite, origin, cx, cy, scale, "", true)
	draw_ingame_sprite(gui, assets, sprite, origin, cx, cy, scale, ingame_button_remap(kind, state))
}

// ingame_glyph_slot is a character's glyph: the fonts start at the space, so
// slot = character - 32; '[' (slot 0x3b) is drawn as the master's crown and
// 0xa7 as the indent arrow.
ingame_glyph_slot :: proc(character: u8) -> int {
	if character == ' ' || character == '\t' { return INGAME_SPACE_SLOT }
	return int(character) - 32
}

@(private = "file")
ingame_glyph_texture :: proc(gui: ^Ingame_Gui, font: Ingame_Font, ramp: Ingame_Ramp, slot: int) -> (rl.Texture, ^Font_Glyph, bool) {
	glyph, found := font_glyph(&gui.fonts[font], slot)
	if !found || glyph.width <= 0 || glyph.height <= 0 || len(glyph.pixels) != glyph.width * glyph.height { return {}, glyph, false }
	key := Ingame_Glyph_Key{font = font, ramp = ramp, slot = slot}
	if texture, cached := gui.glyphs[key]; cached { return texture, glyph, texture.id != 0 }
	pixels := make([]rl.Color, len(glyph.pixels), context.temp_allocator)
	for value, i in glyph.pixels {
		if value != 0 { pixels[i] = gui.ramp_colors[ramp][value] }
	}
	texture := upload_rgba(glyph.width, glyph.height, pixels)
	if texture.id != 0 { rl.SetTextureFilter(texture, .POINT) }
	gui.glyphs[key] = texture
	return texture, glyph, texture.id != 0
}

// ingame_text_width is a text's width in panel pixels: each glyph advances its
// width plus one.
ingame_text_width :: proc(gui: ^Ingame_Gui, font: Ingame_Font, text: string) -> int {
	width := 0
	for i in 0 ..< len(text) {
		glyph, found := font_glyph(&gui.fonts[font], ingame_glyph_slot(text[i]))
		if found { width += glyph.width + 1 }
	}
	return width
}

// draw_ingame_text draws a text at panel point x, y in a text style's font and
// colour ramp, a glyph pixel's value picking its colour from the ramp. It
// returns the x after the text.
draw_ingame_text :: proc(gui: ^Ingame_Gui, font: Ingame_Font, ramp: Ingame_Ramp, origin: rl.Vector2, x, y: int, text: string, scale: i32) -> int {
	s := f32(scale)
	pen := x
	for i in 0 ..< len(text) {
		slot := ingame_glyph_slot(text[i])
		texture, glyph, ok := ingame_glyph_texture(gui, font, ramp, slot)
		if glyph == nil { continue }
		if ok && text[i] != ' ' && text[i] != '\t' {
			position := rl.Vector2{origin.x + f32(pen + int(glyph.hotspot_x)) * s, origin.y + f32(y + INGAME_TEXT_OFFSET_Y + int(glyph.hotspot_y)) * s}
			rl.DrawTextureEx(texture, position, 0, s, rl.WHITE)
		}
		pen += glyph.width + 1
	}
	return pen
}

// draw_ingame_fill tiles a background texture over rectangle (x, y, w, h), from
// the rectangle's own corner, as every GUI texture fill does (0x4476a4).
draw_ingame_fill :: proc(texture: rl.Texture, origin: rl.Vector2, x, y, w, h: int, scale: i32) {
	if texture.id == 0 || w <= 0 || h <= 0 { return }
	s := f32(scale)
	destination := rl.Rectangle{origin.x + f32(x) * s, origin.y + f32(y) * s, f32(w) * s, f32(h) * s}
	rl.DrawTexturePro(texture, rl.Rectangle{0, 0, f32(w), f32(h)}, destination, rl.Vector2{}, 0, rl.WHITE)
}

// draw_ingame_rect fills a rectangle with one colour.
draw_ingame_rect :: proc(origin: rl.Vector2, x, y, w, h: int, scale: i32, colour: rl.Color) {
	s := f32(scale)
	rl.DrawRectangleV(rl.Vector2{origin.x + f32(x) * s, origin.y + f32(y) * s}, rl.Vector2{f32(w) * s, f32(h) * s}, colour)
}

// draw_ingame_outline draws a one-pixel frame inside a rectangle.
draw_ingame_outline :: proc(origin: rl.Vector2, x, y, w, h: int, scale: i32, colour: rl.Color) {
	draw_ingame_rect(origin, x, y, w, 1, scale, colour)
	draw_ingame_rect(origin, x, y + h - 1, w, 1, scale, colour)
	draw_ingame_rect(origin, x, y, 1, h, scale, colour)
	draw_ingame_rect(origin, x + w - 1, y, 1, h, scale, colour)
}

// draw_ingame_bevel draws the one-pixel bevel around a bar (0x4476d6): the top
// and left edges in the dark texture, the right and bottom edges in the bright one.
draw_ingame_bevel :: proc(gui: ^Ingame_Gui, origin: rl.Vector2, x, y, w, h: int, scale: i32) {
	draw_ingame_fill(gui.dark, origin, x, y, w, 1, scale)
	draw_ingame_fill(gui.dark, origin, x, y, 1, h, scale)
	draw_ingame_fill(gui.bright, origin, x + w - 1, y + 1, 1, h - 1, scale)
	draw_ingame_fill(gui.bright, origin, x + 1, y + h - 1, w - 1, 1, scale)
}

// draw_ingame_bar draws a percentage bar in its bevel (x, y, w, h): the inner
// rectangle in the dark texture, then pct% of its width in the colour bar's
// gradient, cut off rather than squeezed, so a low value shows only the red start
// (0x4477f0). A master's education bar (`solid`) is filled in one colour instead.
draw_ingame_bar :: proc(gui: ^Ingame_Gui, origin: rl.Vector2, x, y, w, h: int, percent: int, scale: i32, solid := false) {
	draw_ingame_bevel(gui, origin, x, y, w, h, scale)
	ix, iy, iw, ih := x + 1, y + 1, w - 2, h - 2
	if iw <= 0 || ih <= 0 { return }
	if solid {
		draw_ingame_rect(origin, ix, iy, iw, ih, scale, gui.palette[INGAME_MASTER_BAR_INDEX])
		return
	}
	draw_ingame_fill(gui.dark, origin, ix, iy, iw, ih, scale)
	filled := clamp(percent, 0, 100) * iw / 100
	for column in 0 ..< filled {
		index := min(255, (column * 100 / iw) * 255 / 100)
		draw_ingame_rect(origin, ix + column, iy, 1, ih, scale, gui.bar_colors[index])
	}
}
