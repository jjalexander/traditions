package cultures

import rl "vendor:raylib"

// Sharp bilinear sampling for the mission's pixel art (engine presentation, not
// the original's). At a zoom that is not a whole number, nearest sampling draws
// some art pixels one screen pixel wider than others, so edges look uneven and
// shimmer while scrolling. This shader keeps each art pixel a hard square and
// blends only across the one screen pixel where two art pixels meet: the
// texture coordinate is pushed to the nearest texel centre except inside that
// seam, then the four neighbouring texels are blended by hand, weighted by
// alpha so transparent texels add no dark fringe. Zoomed out (an art pixel
// smaller than a screen pixel) it is plain bilinear. It reads texels itself, so
// the textures keep their `.POINT` filter.
SHARP_BILINEAR_FRAGMENT :: `#version 330
in vec2 fragTexCoord;
in vec4 fragColor;
uniform sampler2D texture0;
uniform vec4 colDiffuse;
out vec4 finalColor;

void main() {
    vec2 size = vec2(textureSize(texture0, 0));
    vec2 pix = fragTexCoord * size;
    // Screen pixels per art pixel; at or below 1 the result is plain bilinear.
    vec2 scale = max(1.0 / max(fwidth(pix), vec2(1e-5)), vec2(1.0));
    vec2 cell = floor(pix);
    vec2 offset = fract(pix) - 0.5;
    vec2 region = 0.5 - 0.5 / scale;
    vec2 sharp = cell + (offset - clamp(offset, -region, region)) * scale + 0.5;
    vec2 p = sharp - 0.5;
    vec2 base = floor(p);
    vec2 w = p - base;
    ivec2 i = ivec2(base);
    ivec2 last = ivec2(size) - 1;
    vec4 a = texelFetch(texture0, clamp(i, ivec2(0), last), 0);
    vec4 b = texelFetch(texture0, clamp(i + ivec2(1, 0), ivec2(0), last), 0);
    vec4 c = texelFetch(texture0, clamp(i + ivec2(0, 1), ivec2(0), last), 0);
    vec4 d = texelFetch(texture0, clamp(i + ivec2(1, 1), ivec2(0), last), 0);
    vec4 top = mix(vec4(a.rgb * a.a, a.a), vec4(b.rgb * b.a, b.a), w.x);
    vec4 bottom = mix(vec4(c.rgb * c.a, c.a), vec4(d.rgb * d.a, d.a), w.x);
    vec4 premultiplied = mix(top, bottom, w.y);
    vec4 texel = premultiplied.a > 0.0 ? vec4(premultiplied.rgb / premultiplied.a, premultiplied.a) : vec4(0.0);
    finalColor = texel * colDiffuse * fragColor;
}
`

sharp_bilinear_shader: rl.Shader
sharp_bilinear_tried: bool

// sharp_bilinear_begin starts drawing through the shader, loading it on first
// use; it reports false (and draws as before) when the shader did not compile.
sharp_bilinear_begin :: proc() -> bool {
	if !sharp_bilinear_tried {
		sharp_bilinear_tried = true
		sharp_bilinear_shader = rl.LoadShaderFromMemory(nil, SHARP_BILINEAR_FRAGMENT)
	}
	if !rl.IsShaderValid(sharp_bilinear_shader) { return false }
	rl.BeginShaderMode(sharp_bilinear_shader)
	return true
}

sharp_bilinear_end :: proc(active: bool) {
	if active { rl.EndShaderMode() }
}
