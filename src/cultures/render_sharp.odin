package cultures

import "core:strings"
import rl "vendor:raylib"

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
Pixel_Art_Filter :: enum {
	Sharp,
	Smooth,
}

pixel_art_filter: Pixel_Art_Filter = .Sharp

@(private = "file")
PIXEL_ART_HEADER :: `#version 330
in vec2 fragTexCoord;
in vec4 fragColor;
uniform sampler2D texture0;
uniform vec4 colDiffuse;
out vec4 finalColor;

ivec2 last_texel;

vec4 fetch_premultiplied(ivec2 i) {
    vec4 c = texelFetch(texture0, clamp(i, ivec2(0), last_texel), 0);
    return vec4(c.rgb * c.a, c.a);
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
    return texel * colDiffuse * fragColor;
}
`

@(private = "file")
SHARP_MAIN :: `
void main() {
    vec2 size = vec2(textureSize(texture0, 0));
    last_texel = ivec2(size) - 1;
    vec2 pix = fragTexCoord * size;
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
    vec2 pix = fragTexCoord * size;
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
pixel_art_shaders: [Pixel_Art_Filter]rl.Shader
@(private = "file")
pixel_art_tried: [Pixel_Art_Filter]bool

// pixel_art_begin starts drawing through the current filter's shader, loading
// it on first use; it reports false (and draws as before) when the shader did
// not compile.
pixel_art_begin :: proc() -> bool {
	filter := pixel_art_filter
	if !pixel_art_tried[filter] {
		pixel_art_tried[filter] = true
		main_part := filter == .Smooth ? SMOOTH_MAIN : SHARP_MAIN
		source := strings.concatenate({PIXEL_ART_HEADER, main_part}, context.temp_allocator)
		pixel_art_shaders[filter] = rl.LoadShaderFromMemory(nil, strings.clone_to_cstring(source, context.temp_allocator))
	}
	if !rl.IsShaderValid(pixel_art_shaders[filter]) { return false }
	rl.BeginShaderMode(pixel_art_shaders[filter])
	return true
}

pixel_art_end :: proc(active: bool) {
	if active { rl.EndShaderMode() }
}

pixel_art_filter_name :: proc(filter: Pixel_Art_Filter) -> string {
	return filter == .Smooth ? "smooth (edge smoothing)" : "sharp (even pixels)"
}
