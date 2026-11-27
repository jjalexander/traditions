package cultures

import "core:strings"
import rl "vendor:raylib"
import rlgl "vendor:raylib/rlgl"

// Pixel art filters for the mission's world pass (engine presentation, not the
// original's). Both read texels themselves, so the textures keep their `.POINT`
// filter, and both work in premultiplied alpha so transparent texels add no
// dark fringe. Zoomed out (an art pixel smaller than a screen pixel) both are
// plain bilinear.
//
// Sharp: at a zoom that is not a whole number, nearest sampling draws some art
// pixels one screen pixel wider than others, so edges look uneven and shimmer
// while scrolling. Sharp bilinear keeps each art pixel a hard square and
// blends only across the one screen pixel where two art pixels meet: the
// texture coordinate is pushed to the nearest texel centre except inside that
// seam, then the four neighbouring texels are blended.
//
// Smooth: sharp, plus corner smoothing in the manner of Scale2x and xBR level
// 1 (this engine's own formulation). Each art pixel is split into quadrants;
// in a quadrant whose two neighbours toward the corner match each other but
// not the pixel, and where neither continues past the pixel on the far side
// (Scale2x's test, which keeps one-pixel lines and checkerboards intact), the
// corner beyond the 45-degree line through the edge midpoints takes the
// neighbours' colour, antialiased over one screen pixel. Stair steps become
// diagonals; it changes the look of the art, so it is a choice (F9).
//
// Indexed sprites (creature_sprites.odin): people and animals are stored once
// per frame as palette indices and coloured here, so each person's own colours
// cost a palette row, not a texture per frame. The same shaders draw both
// kinds, so the world pass never switches shader (a switch flushes raylib's
// batch). An indexed quad is drawn with its texture coordinates moved right by
// INDEXED_SPRITE_U_OFFSET texture widths; its vertex colour carries the
// brightness in red, the palette number in green (low byte) and blue (high
// byte), and the carry palette in alpha (0 for none). Each texel of an index
// page holds the index in red and its kind in green: palette (the draw's
// palette, entries 224-255 from the carry palette where it paints them), system
// (palette 0, the system palette, for encoding three) or shadow (black at the
// texel's alpha). The palette texture sits on its own texture unit, which
// raylib's batch never touches, so it survives every batch flush.
Pixel_Art_Filter :: enum {
	Sharp,
	Smooth,
}

pixel_art_filter: Pixel_Art_Filter = .Sharp

INDEXED_SPRITE_U_OFFSET :: 2
INDEXED_PALETTE_UNIT :: 8
INDEXED_TEXEL_PALETTE :: 0
INDEXED_TEXEL_SYSTEM :: 1
INDEXED_TEXEL_SHADOW :: 2
// The palette texture holds this many palettes of 256 entries side by side per row.
INDEXED_PALETTES_PER_ROW :: 16

@(private = "file")
PIXEL_ART_HEADER :: `#version 330
in vec2 fragTexCoord;
in vec4 fragColor;
uniform sampler2D texture0;
uniform sampler2D palette;
uniform vec4 colDiffuse;
out vec4 finalColor;

ivec2 last_texel;
bool indexed;
int draw_palette;
int carry_palette;

ivec2 palette_entry(int number, int index) {
    return ivec2((number % 16) * 256 + index, number / 16);
}

// prepare reads the quad's kind and returns its texture coordinate.
vec2 prepare() {
    indexed = fragTexCoord.x >= 1.5;
    if (!indexed) return fragTexCoord;
    draw_palette = int(fragColor.g * 255.0 + 0.5) + 256 * int(fragColor.b * 255.0 + 0.5);
    carry_palette = int(fragColor.a * 255.0 + 0.5);
    return fragTexCoord - vec2(2.0, 0.0);
}

// premultiplied colours a texel (an index-page texel through its palette) and
// premultiplies it.
vec4 premultiplied(vec4 c) {
    if (indexed) {
        if (c.a == 0.0) return vec4(0.0);
        int index = int(c.r * 255.0 + 0.5);
        int kind = int(c.g * 255.0 + 0.5);
        vec3 rgb = vec3(0.0);
        if (kind == 0) {
            vec4 entry = vec4(0.0);
            if (index >= 224 && carry_palette > 0) entry = texelFetch(palette, palette_entry(carry_palette, index), 0);
            if (entry.a == 0.0) entry = texelFetch(palette, palette_entry(draw_palette, index), 0);
            rgb = entry.rgb;
        } else if (kind == 1) {
            rgb = texelFetch(palette, palette_entry(0, index), 0).rgb;
        }
        c = vec4(rgb, c.a);
    }
    return vec4(c.rgb * c.a, c.a);
}

vec4 fetch_premultiplied(ivec2 i) {
    return premultiplied(texelFetch(texture0, clamp(i, ivec2(0), last_texel), 0));
}

// Sharp bilinear at pix (texel units), scale = screen pixels per texel.
vec4 sharp_bilinear(vec2 pix, vec2 scale) {
    vec2 cell = floor(pix);
    vec2 offset = fract(pix) - 0.5;
    vec2 region = 0.5 - 0.5 / scale;
    vec2 p = cell + (offset - clamp(offset, -region, region)) * scale;
    vec2 base = floor(p);
    vec2 w = p - base;
    ivec2 i = ivec2(base);
    vec4 top = mix(fetch_premultiplied(i), fetch_premultiplied(i + ivec2(1, 0)), w.x);
    vec4 bottom = mix(fetch_premultiplied(i + ivec2(0, 1)), fetch_premultiplied(i + ivec2(1, 1)), w.x);
    return mix(top, bottom, w.y);
}

vec4 finish(vec4 premultiplied) {
    vec4 texel = premultiplied.a > 0.0 ? vec4(premultiplied.rgb / premultiplied.a, premultiplied.a) : vec4(0.0);
    vec4 tint = indexed ? vec4(fragColor.rrr, 1.0) : fragColor;
    return texel * colDiffuse * tint;
}
`

// Point sampling, as a .POINT texture under raylib's own shader: used for
// indexed sprites drawn outside the world pass (the house window's figures,
// mission captures, the map inspector). The texel comes from the sampler
// itself, so it is the one the hardware's point filter picks.
@(private = "file")
NEAREST_MAIN :: `
void main() {
    vec2 uv = prepare();
    finalColor = finish(premultiplied(texture(texture0, uv)));
}
`

@(private = "file")
SHARP_MAIN :: `
void main() {
    vec2 size = vec2(textureSize(texture0, 0));
    last_texel = ivec2(size) - 1;
    vec2 pix = prepare() * size;
    vec2 scale = max(1.0 / max(fwidth(pix), vec2(1e-5)), vec2(1.0));
    finalColor = finish(sharp_bilinear(pix, scale));
}
`

@(private = "file")
SMOOTH_MAIN :: `
bool same(vec4 a, vec4 b) {
    vec4 d = abs(a - b);
    return max(max(d.r, d.g), max(d.b, d.a)) < 0.125;
}

void main() {
    vec2 size = vec2(textureSize(texture0, 0));
    last_texel = ivec2(size) - 1;
    vec2 pix = prepare() * size;
    vec2 texels_per_pixel = max(fwidth(pix), vec2(1e-5));
    vec2 scale = max(1.0 / texels_per_pixel, vec2(1.0));
    vec4 result = sharp_bilinear(pix, scale);
    // Corners only once an art pixel spans more than a screen pixel and a half.
    if (min(scale.x, scale.y) > 1.5) {
        vec2 cellf = floor(pix);
        ivec2 cell = ivec2(cellf);
        vec2 f = pix - cellf - 0.5;
        ivec2 dir = ivec2(f.x < 0.0 ? -1 : 1, f.y < 0.0 ? -1 : 1);
        vec4 centre = fetch_premultiplied(cell);
        vec4 side = fetch_premultiplied(cell + ivec2(dir.x, 0));
        vec4 vertical = fetch_premultiplied(cell + ivec2(0, dir.y));
        vec4 far_side = fetch_premultiplied(cell - ivec2(dir.x, 0));
        vec4 far_vertical = fetch_premultiplied(cell - ivec2(0, dir.y));
        if (same(side, vertical) && !same(side, centre) && !same(vertical, far_side) && !same(side, far_vertical)) {
            float inside = abs(f.x) + abs(f.y) - 0.5;
            float width = 0.5 * (texels_per_pixel.x + texels_per_pixel.y);
            float a = clamp(inside / width + 0.5, 0.0, 1.0);
            result = mix(result, mix(side, vertical, 0.5), a);
        }
    }
    finalColor = finish(result);
}
`

@(private = "file")
Sprite_Shader :: enum {
	Nearest,
	Sharp,
	Smooth,
}

@(private = "file")
sprite_shaders: [Sprite_Shader]rl.Shader
@(private = "file")
sprite_shaders_tried: [Sprite_Shader]bool
// A filter shader is current: the world pass between pixel_art_begin and end.
@(private = "file")
pixel_art_active: bool
// The nearest shader was begun for indexed sprites outside the world pass.
@(private = "file")
indexed_shader_begun: bool
@(private = "file")
indexed_palette_bound: u32

@(private = "file")
sprite_shader :: proc(kind: Sprite_Shader) -> (rl.Shader, bool) {
	if !sprite_shaders_tried[kind] {
		sprite_shaders_tried[kind] = true
		main_part := kind == .Smooth ? SMOOTH_MAIN : kind == .Sharp ? SHARP_MAIN : NEAREST_MAIN
		source := strings.concatenate({PIXEL_ART_HEADER, main_part}, context.temp_allocator)
		shader := rl.LoadShaderFromMemory(nil, strings.clone_to_cstring(source, context.temp_allocator))
		if rl.IsShaderValid(shader) {
			unit := i32(INDEXED_PALETTE_UNIT)
			rl.SetShaderValue(shader, rl.GetShaderLocation(shader, "palette"), &unit, .INT)
		}
		sprite_shaders[kind] = shader
	}
	return sprite_shaders[kind], rl.IsShaderValid(sprite_shaders[kind])
}

// pixel_art_begin starts drawing through the current filter's shader, loading
// it on first use; it reports false (and draws as before) when the shader did
// not compile.
pixel_art_begin :: proc() -> bool {
	shader, ok := sprite_shader(pixel_art_filter == .Smooth ? .Smooth : .Sharp)
	if !ok { return false }
	rl.BeginShaderMode(shader)
	pixel_art_active = true
	return true
}

pixel_art_end :: proc(active: bool) {
	indexed_sprites_end()
	if active {
		rl.EndShaderMode()
		pixel_art_active = false
	}
}

// indexed_palette_bind puts the palette texture on its own unit. Called when the
// texture is made or replaced; binding id 0 forgets a destroyed one, whose GL
// name a later texture may reuse.
indexed_palette_bind :: proc(id: u32) {
	if id != 0 {
		rlgl.DrawRenderBatchActive()
		rlgl.ActiveTextureSlot(INDEXED_PALETTE_UNIT)
		rlgl.EnableTexture(id)
		rlgl.ActiveTextureSlot(0)
	}
	indexed_palette_bound = id
}

// indexed_sprites_begin makes the current shader one that draws indexed quads:
// the world pass's filter shader already does; elsewhere the nearest shader is
// begun until indexed_sprites_end.
indexed_sprites_begin :: proc(palette: u32) -> bool {
	if palette == 0 { return false }
	if palette != indexed_palette_bound { indexed_palette_bind(palette) }
	if pixel_art_active || indexed_shader_begun { return true }
	shader, ok := sprite_shader(.Nearest)
	if !ok { return false }
	rl.BeginShaderMode(shader)
	indexed_shader_begun = true
	return true
}

// indexed_sprites_end returns to raylib's shader after indexed sprites drawn
// outside the world pass; inside it the filter shader stays.
indexed_sprites_end :: proc() {
	if !indexed_shader_begun { return }
	rl.EndShaderMode()
	indexed_shader_begun = false
}

pixel_art_filter_name :: proc(filter: Pixel_Art_Filter) -> string {
	return filter == .Smooth ? "smooth (edge smoothing)" : "sharp (even pixels)"
}
