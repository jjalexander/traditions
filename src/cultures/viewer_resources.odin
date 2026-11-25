package cultures

import "core:fmt"
import "core:os"
import rl "vendor:raylib"
import rlgl "vendor:raylib/rlgl"

REMAP_DATA_PATH :: "data_v/ve_graphics/remaptables/remaptables.cdf"
IDENTITY_PALETTE_PATH :: "data_v/gg_system/palette.pcx"

Render_Error :: enum {
	None,
	Missing_Asset,
	Archive_Error,
	Invalid_Image,
	Invalid_Library,
	Invalid_Remap,
	Invalid_Font,
	Invalid_Definition,
	Invalid_Map,
}

Render_Assets :: struct {
	data: Archive,
	visuals: Archive,
	maps: Archive,
	remaps: Cdf_Remaps,
	identity_palette: [256]Rgb,
	// Parsed visual libraries are shared by every map load: decoding a library is
	// the expensive part of drawing its first sprite.
	animation_libraries: [dynamic]Named_Bmd,
	// Extraction directory inside the player's installation; empty if unavailable.
	cache_root: string,
}

load_render_assets :: proc(installation: ^Installation, allocator := context.allocator) -> (Render_Assets, Render_Error) {
	assets: Render_Assets
	success := false
	defer if !success {
		destroy_render_assets(&assets)
	}
	assets.animation_libraries = make([dynamic]Named_Bmd, allocator)
	assets.cache_root = cache_root_for(installation, allocator)
	_ = os.make_directory_all(assets.cache_root)
	error: Archive_Error
	assets.data, error = load_archive(installation.archive_paths[0], allocator)
	if error != .None {
		return Render_Assets{}, .Archive_Error
	}
	assets.visuals, error = load_archive(installation.archive_paths[2], allocator)
	if error != .None {
		return Render_Assets{}, .Archive_Error
	}
	assets.maps, error = load_archive(installation.archive_paths[1], allocator)
	if error != .None {
		return Render_Assets{}, .Archive_Error
	}
	bytes, found := archive_read(&assets.visuals, REMAP_DATA_PATH)
	if !found {
		return Render_Assets{}, .Missing_Asset
	}
	remaps, remap_error := parse_cdf_remaps(bytes, allocator)
	if remap_error != .None {
		return Render_Assets{}, .Invalid_Remap
	}
	assets.remaps = remaps
	palette_bytes, palette_found := archive_read(&assets.visuals, IDENTITY_PALETTE_PATH)
	if !palette_found { return Render_Assets{}, .Missing_Asset }
	palette_image, palette_error := parse_pcx(palette_bytes, context.temp_allocator)
	if palette_error != .None { return Render_Assets{}, .Invalid_Image }
	assets.identity_palette = palette_image.palette
	destroy_pcx(&palette_image, context.temp_allocator)
	success = true
	return assets, .None
}

destroy_render_assets :: proc(assets: ^Render_Assets) {
	for &named in assets.animation_libraries { destroy_bmd(&named.library) }
	delete(assets.animation_libraries)
	delete(assets.cache_root)
	destroy_cdf_remaps(&assets.remaps)
	destroy_archive(&assets.maps)
	destroy_archive(&assets.visuals)
	destroy_archive(&assets.data)
	assets^ = Render_Assets{}
}

render_asset_bytes :: proc(assets: ^Render_Assets, name: string) -> ([]u8, bool) {
	if bytes, found := archive_read(&assets.visuals, name); found {
		return bytes, true
	}
	if bytes, found := archive_read(&assets.data, name); found {
		return bytes, true
	}
	if bytes, found := archive_read(&assets.maps, name); found {
		return bytes, true
	}
	return nil, false
}

unload_texture :: proc(texture: ^rl.Texture) {
	if texture.id != 0 {
		rl.UnloadTexture(texture^)
	}
	texture^ = rl.Texture{}
}

upload_rgba :: proc(width, height: int, pixels: []rl.Color) -> rl.Texture {
	if width <= 0 || height <= 0 || len(pixels) != width * height {
		return rl.Texture{}
	}
	// LoadTextureFromImage only reads pixels during this call. Keep ownership
	// with the caller's slice instead of manufacturing a raylib-owned image and
	// invoking native image cleanup for temporary CPU memory.
	if len(pixels) == 0 { return rl.Texture{} }
	// A cache miss may occur between high-level raylib draw calls. Uploading a
	// native texture while their vertices are still queued invalidates renderer
	// state and can turn otherwise valid sprites into horizontal streaks.
	rlgl.DrawRenderBatchActive()
	image := rl.Image{
		data = rawptr(raw_data(pixels)), width = i32(width), height = i32(height),
		mipmaps = 1, format = .UNCOMPRESSED_R8G8B8A8,
	}
	texture := rl.LoadTextureFromImage(image)
	return texture
}

pcx_color :: proc(image: ^Pcx_Image, index: u8, transparent_zero := false) -> rl.Color {
	rgb := image.palette[index]
	alpha := u8(255)
	if transparent_zero && index == 0 { alpha = 0 }
	return rl.Color{rgb.r, rgb.g, rgb.b, alpha}
}

upload_pcx :: proc(image: ^Pcx_Image, transparent_zero := false, allocator := context.temp_allocator) -> rl.Texture {
	pixels := make([]rl.Color, image.width * image.height, allocator)
	defer delete(pixels, allocator)
	for index, i in image.pixels {
		pixels[i] = pcx_color(image, index, transparent_zero)
	}
	return upload_rgba(image.width, image.height, pixels)
}

load_pcx_texture :: proc(assets: ^Render_Assets, name: string, transparent_zero := false, allocator := context.temp_allocator) -> (rl.Texture, Render_Error) {
	bytes, found := render_asset_bytes(assets, name)
	if !found {
		return rl.Texture{}, .Missing_Asset
	}
	image, error := parse_pcx(bytes, allocator)
	if error != .None {
		return rl.Texture{}, .Invalid_Image
	}
	defer destroy_pcx(&image, allocator)
	texture := upload_pcx(&image, transparent_zero, allocator)
	if texture.id == 0 {
		return texture, .Invalid_Image
	}
	return texture, .None
}

find_base_remap :: proc(remaps: ^Cdf_Remaps, name: string) -> (int, bool) {
	for table, i in remaps.tables {
		if entry_name_equal(table.name, name) {
			return i, true
		}
	}
	return 0, false
}

remap_color_index :: proc(remaps: ^Cdf_Remaps, name: string, source: u8) -> (table_index: int, color_index: u8, found: bool) {
	if name == "" {
		// An omitted name retains source indices. Its base-palette selection is
		// content-specific; callers must not treat this as a named-table match.
		return 0, source, len(remaps.tables) > 0
	}
	for derived in remaps.derived {
		if entry_name_equal(derived.name, name) {
			base := &remaps.tables[derived.base_index]
			// A derived remap retains the base colour's low nibble and selects
			// its declared 16-colour variation.
			return int(derived.base_index), (base.remap[source] & 0x0f) | u8((derived.selector & 15) << 4), true
		}
	}
	for table, i in remaps.tables {
		if entry_name_equal(table.name, name) {
			return i, table.remap[source], true
		}
	}
	return 0, 0, false
}

resolve_sprite_rgb :: proc(remaps: ^Cdf_Remaps, identity_palette: ^[256]Rgb, remap_name: string, source: u8) -> (Rgb, bool) {
	if source == 0 { return Rgb{}, true }
	if remap_name == "" {
		if identity_palette == nil { return Rgb{}, false }
		return identity_palette[source], true
	}
	_, index, found := remap_color_index(remaps, remap_name, source)
	if !found || identity_palette == nil { return Rgb{}, false }
	// CDF palettes describe the source artwork. Remapping produces an index in
	// the shared original system palette, not an index in that source palette.
	// In particular, authoring magenta entries must not become visible RGB.
	return identity_palette[index], true
}

// sprite_rgba decodes one sprite into the exact pixels the renderer needs, so the same
// decode can feed a per-sprite texture or a shared sprite page. A person's own
// colour table (person_colors.odin), when given, replaces the remap: pixel v
// takes entry v.
sprite_rgba :: proc(sprite: ^Sprite, remaps: ^Cdf_Remaps, identity_palette: ^[256]Rgb, remap_name: string, shadow := false, allocator := context.temp_allocator, person: ^[256]Rgb = nil) -> ([]rl.Color, bool) {
	if sprite.width <= 0 || sprite.height <= 0 || len(sprite.pixels) != sprite.width * sprite.height {
		return nil, false
	}
	pixels := make([]rl.Color, sprite.width * sprite.height, allocator)
	if sprite.encoding == 3 {
		if len(sprite.coverage) != len(sprite.pixels) || identity_palette == nil {
			delete(pixels, allocator)
			return nil, false
		}
		for source, i in sprite.pixels {
			if sprite.coverage[i] == 0 {
				pixels[i] = rl.Color{0, 0, 0, 0}
				continue
			}
			// The original encoding-three drawer writes palette indices directly,
			// using 254 as its inclusive threshold. Coverage retains explicit zero
			// while excluding index 255 and unwritten trailing pixels.
			rgb := identity_palette[source]
			pixels[i] = rl.Color{rgb.r, rgb.g, rgb.b, 255}
		}
		return pixels, true
	}
	for source, i in sprite.pixels {
		if source == 0 {
			pixels[i] = rl.Color{0, 0, 0, 0}
			continue
		}
		if alpha, masked := bmd_masked_shadow_alpha(sprite, source); shadow && masked {
			// The original 32-bit masked drawer performs a channel-wise RGB >> 1.
			// Alpha compositing flat black at 128 reproduces that coverage without
			// interpreting authoring payload values as palette indices or opacity.
			pixels[i] = rl.Color{0, 0, 0, alpha}
			continue
		}
		if person != nil {
			rgb := person[source]
			pixels[i] = rl.Color{rgb.r, rgb.g, rgb.b, 255}
			continue
		}
		rgb, found := resolve_sprite_rgb(remaps, identity_palette, remap_name, source)
		if !found {
			delete(pixels, allocator)
			return nil, false
		}
		pixels[i] = rl.Color{rgb.r, rgb.g, rgb.b, 255}
	}
	return pixels, true
}

upload_sprite :: proc(sprite: ^Sprite, remaps: ^Cdf_Remaps, identity_palette: ^[256]Rgb, remap_name: string, shadow := false, allocator := context.temp_allocator, person: ^[256]Rgb = nil) -> rl.Texture {
	pixels, ok := sprite_rgba(sprite, remaps, identity_palette, remap_name, shadow, allocator, person)
	if !ok { return rl.Texture{} }
	defer delete(pixels, allocator)
	return upload_rgba(sprite.width, sprite.height, pixels)
}

load_sprite_texture :: proc(assets: ^Render_Assets, library: string, sprite: int, remap_name: string, shadow := false) -> (rl.Texture, Render_Error) {
	bytes, found := render_asset_bytes(assets, library)
	if !found {
		return rl.Texture{}, .Missing_Asset
	}
	bmd, error := parse_bmd(bytes, context.temp_allocator)
	if error != .None {
		return rl.Texture{}, .Invalid_Library
	}
	defer destroy_bmd(&bmd, context.temp_allocator)
	if sprite < 0 || sprite >= len(bmd.sprites) {
		return rl.Texture{}, .Invalid_Library
	}
	return upload_sprite(&bmd.sprites[sprite], &assets.remaps, &assets.identity_palette, remap_name, shadow), .None
}

Bmd_Textures :: struct {
	textures: [dynamic]rl.Texture,
	hotspots: [dynamic]Terrain_Point,
	widths: [dynamic]int,
	heights: [dynamic]int,
	// The library's first bob: textures are indexed by record, callers pass bobs.
	first_bob: int,
}

upload_bmd_textures :: proc(bmd: ^Bmd_File, remaps: ^Cdf_Remaps, identity_palette: ^[256]Rgb, remap_name: string, selected_frames: []int, shadow := false, allocator := context.allocator) -> Bmd_Textures {
	result := Bmd_Textures{
		textures = make([dynamic]rl.Texture, len(bmd.sprites), allocator),
		hotspots = make([dynamic]Terrain_Point, len(bmd.sprites), allocator),
		widths = make([dynamic]int, len(bmd.sprites), allocator),
		heights = make([dynamic]int, len(bmd.sprites), allocator),
		first_bob = int(bmd.first_bob),
	}
	for &sprite, i in bmd.sprites {
		result.hotspots[i] = Terrain_Point{int(sprite.hotspot_x), int(sprite.hotspot_y)}
		result.widths[i] = sprite.width
		result.heights[i] = sprite.height
	}
	// Keep metadata for the complete original library but upload only the
	// selected animation's original bob list. Repeated frame references share
	// one GPU texture, and unresolved out-of-bounds references remain empty.
	// Selected frames are bobs; records start at the library's first bob.
	for frame in selected_frames {
		index := frame - result.first_bob
		if index < 0 || index >= len(bmd.sprites) || result.textures[index].id != 0 { continue }
		result.textures[index] = upload_sprite(&bmd.sprites[index], remaps, identity_palette, remap_name, shadow, context.temp_allocator)
	}
	return result
}

destroy_bmd_textures :: proc(library: ^Bmd_Textures) {
	for &texture in library.textures {
		unload_texture(&texture)
	}
	delete(library.textures)
	delete(library.hotspots)
	delete(library.widths)
	delete(library.heights)
	library^ = Bmd_Textures{}
}

// draw_sprite draws one bob; the library's first bob maps it to a record.
draw_sprite :: proc(library: ^Bmd_Textures, bob: int, position: rl.Vector2, scale: f32, tint := rl.WHITE) {
	sprite := bob - library.first_bob
	if sprite < 0 || sprite >= len(library.textures) {
		return
	}
	texture := library.textures[sprite]
	if texture.id == 0 {
		return
	}
	hotspot := library.hotspots[sprite]
	// The original common BMD drawer adds both signed directory offsets at
	// 0x48d180 before packed or masked encoding dispatch. The inspector uses
	// the same placement rule as the landscape renderer.
	p := rl.Vector2{position.x + f32(hotspot.x) * scale, position.y + f32(hotspot.y) * scale}
	rl.DrawTextureEx(texture, p, 0, scale, tint)
}

gui_artifact_path :: proc(reference: string) -> string {
	// GUI declarations omit their data/ prefix but retain native backslashes in
	// the original resources; archive lookup compares separators portably.
	return fmt.aprintf("data/gui/%s", reference, allocator = context.temp_allocator)
}

render_error_text :: proc(error: Render_Error) -> string {
	switch error {
	case .None: return ""
	case .Missing_Asset: return "required original asset is missing"
	case .Archive_Error: return "original archive could not be opened or parsed"
	case .Invalid_Image: return "PCX image is corrupt or unsupported"
	case .Invalid_Library: return "BMD library/frame is corrupt, unsupported, or out of bounds"
	case .Invalid_Remap: return "remap table data is corrupt or unsupported"
	case .Invalid_Font: return "FNT font is corrupt or unsupported"
	case .Invalid_Definition: return "CIF declaration is corrupt or unsupported"
	case .Invalid_Map: return "map is corrupt or uses an unsupported version"
	}
	return "unknown rendering error"
}
