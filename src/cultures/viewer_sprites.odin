package cultures

import "core:fmt"
import rl "vendor:raylib"

ANIMATION_DATA_PATH :: "data_v/ve_graphics/creatures/z_animation_descriptions.cif"

Sprite_View :: struct {
	set: Animation_Set,
	libraries: [dynamic]Named_Bmd,
	packed: Bmd_Textures,
	shadow: Bmd_Textures,
	selected: int,
	remap_index: int,
	scale: f32,
	has_shadow: bool,
	reference: Animation_Reference,
	error: Render_Error,
	loaded: bool,
}

load_sprite_view :: proc(assets: ^Render_Assets, allocator := context.allocator) -> Sprite_View {
	view := Sprite_View{selected = 0, scale = 2, error = .None}
	// BaseCharacter is a composite male template. Indianer is the first table
	// in the CDF but leaves original template colour classes as magenta; Mann1
	// is the corresponding complete original composite palette.
	if index, found := find_base_remap(&assets.remaps, "Mann1"); found {
		view.remap_index = index
	}
	bytes, found := render_asset_bytes(assets, ANIMATION_DATA_PATH)
	if !found { view.error = .Missing_Asset; return view }
	set, error := parse_animations(bytes, allocator)
	if error != .None { view.error = .Invalid_Definition; return view }
	view.set = set
	view.libraries = make([dynamic]Named_Bmd, allocator)
	view.loaded = true
	reload_sprite_textures(&view, assets)
	return view
}

sprite_remap_name :: proc(view: ^Sprite_View, assets: ^Render_Assets) -> string {
	index := view.remap_index
	if index < 0 { index = 0 }
	if index < len(assets.remaps.tables) { return assets.remaps.tables[index].name }
	index -= len(assets.remaps.tables)
	if index < len(assets.remaps.derived) { return assets.remaps.derived[index].name }
	return assets.remaps.tables[0].name
}

reload_sprite_textures :: proc(view: ^Sprite_View, assets: ^Render_Assets) {
	destroy_bmd_textures(&view.packed)
	destroy_bmd_textures(&view.shadow)
	view.has_shadow = false
	view.reference = Animation_Reference{frame = -1}
	view.error = .None
	if view.selected < 0 || view.selected >= len(view.set.animations) {
		view.error = .Invalid_Definition
		return
	}
	animation := &view.set.animations[view.selected]
	packed_index, packed_found, packed_error := find_animation_library(&assets.visuals, &view.libraries, animation.bob_library)
	if packed_error != .None || !packed_found {
		view.error = .Invalid_Library
		return
	}
	shadow_index := -1
	if animation.shadow_bob_library != "" {
		shadow_found: bool
		shadow_error: Graphics_Error
		shadow_index, shadow_found, shadow_error = find_animation_library(&assets.visuals, &view.libraries, animation.shadow_bob_library)
		if shadow_error != .None || !shadow_found {
			view.error = .Missing_Asset
			return
		}
	}
	shadow: ^Bmd_File
	if shadow_index >= 0 {
		shadow = &view.libraries[shadow_index].library
		view.has_shadow = true
	}
	view.reference = validate_animation(animation, &view.libraries[packed_index].library, shadow)
	remap_name := sprite_remap_name(view, assets)
	selected_frames := selected_animation_frames(animation.bobs[:], animation.bob_offset, context.temp_allocator)
	defer delete(selected_frames)
	view.packed = upload_bmd_textures(&view.libraries[packed_index].library, &assets.remaps, &assets.identity_palette, remap_name, selected_frames[:])
	if shadow_index >= 0 {
		shadow_frames := selected_animation_frames(animation.bobs[:], animation.bob_offset + animation.shadow_bob_offset, context.temp_allocator)
		defer delete(shadow_frames)
		view.shadow = upload_bmd_textures(&view.libraries[shadow_index].library, &assets.remaps, &assets.identity_palette, remap_name, shadow_frames[:], true)
	}
}

destroy_sprite_view :: proc(view: ^Sprite_View) {
	destroy_bmd_textures(&view.packed)
	destroy_bmd_textures(&view.shadow)
	for &named in view.libraries { destroy_bmd(&named.library) }
	delete(view.libraries)
	destroy_animations(&view.set)
	view^ = Sprite_View{}
}

sprite_change_animation :: proc(view: ^Sprite_View, assets: ^Render_Assets, delta: int) {
	if len(view.set.animations) == 0 { return }
	view.selected = (view.selected + delta) % len(view.set.animations)
	if view.selected < 0 { view.selected += len(view.set.animations) }
	reload_sprite_textures(view, assets)
}

sprite_change_remap :: proc(view: ^Sprite_View, assets: ^Render_Assets, delta: int) {
	count := len(assets.remaps.tables) + len(assets.remaps.derived)
	if count == 0 { return }
	view.remap_index = (view.remap_index + delta) % count
	if view.remap_index < 0 { view.remap_index += count }
	reload_sprite_textures(view, assets)
}

// sprite_animation_period_ms converts the declared animation speed to a frame
// period. The installed animation table only declares 6 and 12, and the viewer
// reads them as hundredths of a second per frame (60 ms and 120 ms). The
// original cadence has not been measured against a capture, so the inspector
// prints the declared value next to the frame count.
sprite_animation_period_ms :: proc(speed: int) -> int {
	period := speed * 10
	return period > 0 ? period : 100
}

sprite_animation_frame :: proc(time: f64, speed, frames: int) -> int {
	if frames <= 0 { return 0 }
	if time <= 0 { return 0 }
	period := sprite_animation_period_ms(speed)
	return int(time * 1000) / period % frames
}

draw_sprite_view :: proc(view: ^Sprite_View, assets: ^Render_Assets, time: f64) {
	rl.DrawText("SPRITE INSPECTOR  [<-/-> animation]  [R remap]  [-/+ scale]", 24, 86, HUD_TEXT_SIZE, rl.RAYWHITE)
	if view.error != .None {
		rl.DrawText(fmt.ctprintf("%s", render_error_text(view.error)), 24, 122, HUD_TEXT_SIZE, rl.ORANGE)
		return
	}
	if view.selected < 0 || view.selected >= len(view.set.animations) { return }
	animation := &view.set.animations[view.selected]
	rl.DrawText(fmt.ctprintf("%d/%d  %s", view.selected + 1, len(view.set.animations), animation.name), 24, 118, HUD_TEXT_SIZE, rl.RAYWHITE)
	rl.DrawText(fmt.ctprintf("Packed: %s  Shadow: %s", animation.bob_library, animation.shadow_bob_library), 24, 150, HUD_TEXT_SIZE, rl.LIGHTGRAY)
	rl.DrawText(fmt.ctprintf("Remap: %s  (%d/%d)", sprite_remap_name(view, assets), view.remap_index + 1, len(assets.remaps.tables) + len(assets.remaps.derived)), 24, 176, HUD_TEXT_SIZE, rl.LIGHTGRAY)
	rl.DrawText(fmt.ctprintf("Frames: %d  declared speed: %d  bob offset: %d", len(animation.bobs), animation.speed, animation.bob_offset), 24, 202, HUD_TEXT_SIZE, rl.LIGHTGRAY)
	if view.reference.error != .None {
		rl.DrawText(fmt.ctprintf("UNRESOLVED ORIGINAL REFERENCE: %v at frame %d", view.reference.error, view.reference.frame), 24, 228, HUD_TEXT_SIZE, rl.ORANGE)
	}
	if len(animation.bobs) == 0 { return }
	frame_index := sprite_animation_frame(time, animation.speed, len(animation.bobs))
	frame := animation.bob_offset + animation.bobs[frame_index]
	position := rl.Vector2{f32(rl.GetScreenWidth()) / 2, f32(rl.GetScreenHeight()) / 2 + 110}
	if view.has_shadow {
		shadow_frame := animation.bob_offset + animation.shadow_bob_offset + animation.bobs[frame_index]
		// Encoding-two textures already encode the demonstrated 32-bit RGB >> 1
		// coverage. Do not apply a second arbitrary sprite-shading multiplier.
		draw_sprite(&view.shadow, shadow_frame, position, view.scale, rl.WHITE)
	}
	draw_sprite(&view.packed, frame, position, view.scale)
	rl.DrawText(fmt.ctprintf("Frame %d/%d: bob %d", frame_index + 1, len(animation.bobs), frame), 24, rl.GetScreenHeight() - 38, HUD_TEXT_SIZE, rl.LIGHTGRAY)
}
