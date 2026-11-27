package cultures

import "core:testing"
import rl "vendor:raylib"

@(test)
creature_texels_keep_indices_shadows_and_system_colours :: proc(t: ^testing.T) {
	// Packed: index 0 is transparent, every other index takes the draw's palette.
	pixels := [4]u8{0, 5, 224, 255}
	packed := Sprite{encoding = 1, width = 2, height = 2, pixels = pixels[:]}
	texels, uses_palette, ok := creature_sprite_texels(&packed, false)
	testing.expect(t, ok)
	testing.expect(t, uses_palette)
	testing.expect_value(t, texels[0], rl.Color{})
	testing.expect_value(t, texels[1], rl.Color{5, INDEXED_TEXEL_PALETTE, 0, 255})
	testing.expect_value(t, texels[2], rl.Color{224, INDEXED_TEXEL_PALETTE, 0, 255})
	testing.expect_value(t, texels[3], rl.Color{255, INDEXED_TEXEL_PALETTE, 0, 255})

	// A masked shadow is black at half coverage and needs no palette; the same
	// sprite drawn as a body takes the palette.
	masked := Sprite{encoding = 2, width = 2, height = 2, pixels = pixels[:]}
	texels, uses_palette, ok = creature_sprite_texels(&masked, true)
	testing.expect(t, ok)
	testing.expect(t, !uses_palette)
	testing.expect_value(t, texels[0], rl.Color{})
	testing.expect_value(t, texels[1], rl.Color{0, INDEXED_TEXEL_SHADOW, 0, 128})
	texels, uses_palette, ok = creature_sprite_texels(&masked, false)
	testing.expect(t, ok && uses_palette)
	testing.expect_value(t, texels[1], rl.Color{5, INDEXED_TEXEL_PALETTE, 0, 255})

	// Encoding three: system colours where covered, index 0 included.
	coverage := [4]u8{1, 0, 1, 1}
	system := Sprite{encoding = 3, width = 2, height = 2, pixels = pixels[:], coverage = coverage[:]}
	texels, uses_palette, ok = creature_sprite_texels(&system, false)
	testing.expect(t, ok)
	testing.expect(t, !uses_palette)
	testing.expect_value(t, texels[0], rl.Color{0, INDEXED_TEXEL_SYSTEM, 0, 255})
	testing.expect_value(t, texels[1], rl.Color{})

	// Malformed sprites do not decode.
	short := Sprite{encoding = 1, width = 3, height = 2, pixels = pixels[:]}
	_, _, ok = creature_sprite_texels(&short, false)
	testing.expect(t, !ok)
}

@(test)
sprite_shelves_fill_rows_and_report_a_full_page :: proc(t: ^testing.T) {
	shelf := sprite_shelf_new(12, 12)
	x, y, ok := sprite_shelf_place(&shelf, 4, 3)
	testing.expect(t, ok)
	testing.expect_value(t, x, 1)
	testing.expect_value(t, y, 1)
	// The next sprite goes right of it, past one pad pixel.
	x, y, ok = sprite_shelf_place(&shelf, 4, 2)
	testing.expect(t, ok)
	testing.expect_value(t, x, 6)
	testing.expect_value(t, y, 1)
	// No room left on the row: a new shelf under the tallest sprite of the last.
	x, y, ok = sprite_shelf_place(&shelf, 4, 4)
	testing.expect(t, ok)
	testing.expect_value(t, x, 1)
	testing.expect_value(t, y, 5)
	_, _, ok = sprite_shelf_place(&shelf, 9, 4)
	testing.expect(t, !ok)
	testing.expect_value(t, sprite_shelf_page_size(10, 20), MAP_SPRITE_PAGE_SIZE)
	testing.expect_value(t, sprite_shelf_page_size(3000, 20), 3002)
}
