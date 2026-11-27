package cultures

import "core:math"
import rl "vendor:raylib"

// Our own building art. ENGINE DESIGN (the user's request), not the original's
// art: the tribe variants (tribe_houses.odin) borrow one of the tribe's
// buildings for each Viking house, and where that building belongs to another
// role (the Inuit woodcutter drawn as their hunter's igloo, the Maya school as
// their temple) the variant is drawn with a picture painted here instead.
//
// Nothing here is copied from the game. Each building is described as a few
// solid shapes (domes, cones, boxes, poles, panels) in a small 3D scene round
// the house's anchor; the painter samples their surfaces, keeps the nearest
// one per pixel, shades it with one light from the left, gives it a material
// (ice bricks, hide, wood, thatch, stone ...), casts a ground shadow to the
// right, and outlines the result like the game's sprites. The picture is
// painted when a house of the type is first drawn and kept as an ordinary
// texture with a hotspot, so it is drawn, lit and picked like the donor's.

// The canvas a building is painted on, and where its anchor (the house's map
// cell) lies on it.
ART_W :: 320
ART_H :: 320
ART_ANCHOR_X :: 160
ART_ANCHOR_Y :: 220
// Screen pixels per unit of ground depth: map rows are 14 pixels apart for
// cells about 28 deep on the ground.
ART_SQUASH :: f32(0.5)

// Where a shape's ground shadow falls per unit of height (right and a little
// down, as the game's shadows).
ART_SHADOW_X :: f32(0.85)
ART_SHADOW_Z :: f32(0.3)

Art_Material :: enum u8 {
	Ice,
	Snow,
	Hide,
	Hide_Light,
	Fur,
	Wood,
	Wood_Light,
	Log_End,
	Bark,
	Thatch,
	Stone,
	Sandstone,
	Plaster,
	Clay,
	Hole,
	Fire,
	Water,
	Bone,
	Metal,
	Red,
	Turquoise,
	Yellow,
	Black,
	White,
	Leaf,
	Grain,
	Rope,
	Reed,
}

Art_Canvas :: struct {
	rgb:    [][3]f32,
	depth:  []f32,
	filled: []bool,
	shadow: []bool,
	seed:   u32,
	// While above 0, samples are drawn `scale` times as far from `pivot` (a
	// yard's props, drawn larger than life to read at the game's size).
	pivot:  [3]f32,
	scale:  f32,
}

// How much larger than life a workplace's props are drawn.
ART_PROP_SCALE :: f32(1.6)

// art_prop_at: the next prop stands at (x, z), drawn larger round it.
art_prop_at :: proc(c: ^Art_Canvas, x, z: f32) {
	c.pivot = {x, 0, z}
	c.scale = ART_PROP_SCALE
}

// The ground a building stands on, from its type's base area: the cells'
// extent and the door (its entry cell), in scene units round the anchor (x
// right, z towards the viewer).
Art_Lot :: struct {
	x0, x1, z0, z1: f32,
	door_x, door_z: f32,
}

// house_art_role: the tribe, Viking house and its role a tribe variant stands
// for; false for any other type (an original house, a tribe's own building
// filling a role).
house_art_role :: proc(set: ^House_Set, house: int) -> (tribe: int, role: Tribe_House_Role, viking: string, ok: bool) {
	if set == nil || house < len(set.houses) - len(set.variant_sources) || house >= len(set.houses) { return }
	for entry in set.tribe_houses {
		if entry.house != house { continue }
		for r in VIKING_HOUSE_ROLES {
			if entry_name_equal(r.house, entry.viking) { return entry.tribe, r.role, r.house, true }
		}
	}
	return
}

// house_art_painted: a variant is drawn with a picture of ours unless its
// donor is the building it stands for: the variant a placed tribal building
// joins the tree as (the Inuit hunter's igloo as their hunter's tent), and
// the temple. Every other variant borrowed a building another house also
// shows, and gets its own picture [O: the user saw buildings sharing one].
house_art_painted :: proc(set: ^House_Set, house: int) -> bool {
	_, role, _, ok := house_art_role(set, house)
	if !ok || role == .Temple { return false }
	for s in set.tribe_house_switches { if s.variant == house { return false } }
	return true
}

// house_art_key: one picture per tribe and Viking house.
house_art_key :: proc(tribe: int, viking: string) -> int {
	for r, i in VIKING_HOUSE_ROLES { if entry_name_equal(r.house, viking) { return tribe * 64 + i } }
	return tribe * 64 + 63
}

// house_art_lot: the lot of a house type's base area and entry.
house_art_lot :: proc(runs: []Area_Run, entry_x, entry_y: int) -> Art_Lot {
	lot := Art_Lot{x0 = max(f32), x1 = -max(f32), z0 = max(f32), z1 = -max(f32)}
	for run in runs {
		for k in 0 ..< run.count {
			half := 2 * (run.x + k) + (run.row & 1)
			x := f32(half) * MAP_HALF_WIDTH / 2
			z := f32(run.row) * MAP_HALF_HEIGHT / ART_SQUASH
			lot.x0, lot.x1 = min(lot.x0, x - 16), max(lot.x1, x + 16)
			lot.z0, lot.z1 = min(lot.z0, z - 14), max(lot.z1, z + 14)
		}
	}
	if lot.x0 > lot.x1 { lot = Art_Lot{-60, 60, -70, 70, 0, 70} }
	lot.door_x = f32(2 * entry_x + (entry_y & 1)) * MAP_HALF_WIDTH / 2
	lot.door_z = f32(entry_y) * MAP_HALF_HEIGHT / ART_SQUASH
	return lot
}

// ---------------------------------------------------------------- painter

art_canvas_make :: proc(seed: u32, allocator := context.allocator) -> Art_Canvas {
	n := ART_W * ART_H
	return Art_Canvas{
		rgb    = make([][3]f32, n, allocator),
		depth  = make([]f32, n, allocator),
		filled = make([]bool, n, allocator),
		shadow = make([]bool, n, allocator),
		seed   = seed,
	}
}

art_canvas_destroy :: proc(c: ^Art_Canvas) {
	delete(c.rgb)
	delete(c.depth)
	delete(c.filled)
	delete(c.shadow)
}

art_norm :: proc(v: [3]f32) -> [3]f32 {
	l := math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
	if l <= 0 { return {0, 1, 0} }
	return v / l
}

art_dot :: proc(a, b: [3]f32) -> f32 { return a.x * b.x + a.y * b.y + a.z * b.z }

art_cross :: proc(a, b: [3]f32) -> [3]f32 {
	return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}
}

art_hash :: proc(x, y: i32, seed: u32) -> f32 {
	h := u32(x) * 374761393 + u32(y) * 668265263 + seed * 2246822519
	h = (h ~ (h >> 13)) * 1274126177
	h = h ~ (h >> 16)
	return f32(h & 0xffff) / 65535
}

// art_noise: smooth value noise in 0..1.
art_noise :: proc(x, y: f32, seed: u32) -> f32 {
	ix, iy := math.floor(x), math.floor(y)
	fx, fy := x - ix, y - iy
	sx, sy := fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
	a := art_hash(i32(ix), i32(iy), seed)
	b := art_hash(i32(ix) + 1, i32(iy), seed)
	c := art_hash(i32(ix), i32(iy) + 1, seed)
	d := art_hash(i32(ix) + 1, i32(iy) + 1, seed)
	return (a + (b - a) * sx) + ((c + (d - c) * sx) - (a + (b - a) * sx)) * sy
}

// art_blocks: a wall of blocks `w` by `h` with staggered rows; the block's
// own random value and whether (a, b) falls on the mortar.
art_blocks :: proc(a, b, w, h, mortar: f32, seed: u32) -> (value: f32, joint: bool) {
	row := math.floor(b / h)
	shift := f32(i32(row) & 1) * w / 2
	column := math.floor((a + shift) / w)
	fb := b / h - row
	fa := (a + shift) / w - column
	value = art_hash(i32(column), i32(row), seed)
	// Each block is bevelled: lit along its top, shaded along its foot and
	// its right side.
	bevel := f32(1)
	if fb < mortar + 0.18 { bevel = 0.78 } else if fb > 0.82 { bevel = 1.12 }
	if fa > 1 - mortar * h / w - 0.08 { bevel *= 0.88 }
	return value * 0.5 + bevel - 0.75, fb < mortar || fa < mortar * h / w
}

// art_material: a material's colour at surface coordinates (a, b), in
// pixels round and along the surface; whether light shades it, and its gloss.
art_material :: proc(c: ^Art_Canvas, m: Art_Material, a, b: f32) -> (col: [3]f32, lit: bool, gloss: f32) {
	seed := c.seed
	fine := art_hash(i32(math.floor(a)), i32(math.floor(b)), seed + 7) - 0.5
	soft := art_noise(a * 0.3, b * 0.3, seed + 1)
	switch m {
	case .Ice:
		v, joint := art_blocks(a, b, 18, 10, 0.13, seed + 3)
		if joint { return {0.42, 0.58, 0.76}, true, 0.2 }
		k := 0.70 + 0.36 * v + 0.05 * fine
		return {0.80 * k, 0.91 * k, 1.0 * k}, true, 0.6
	case .Snow:
		return [3]f32{0.93, 0.96, 1.0} * (0.95 + 0.06 * fine), true, 0.2
	case .Hide, .Hide_Light:
		base := m == .Hide ? [3]f32{0.50, 0.31, 0.16} : [3]f32{0.74, 0.58, 0.38}
		k := 0.78 + 0.34 * soft + 0.08 * fine
		if art_noise(a * 0.12, b * 0.12, seed + 11) > 0.74 { k *= 0.72 }
		return base * k, true, 0.05
	case .Fur:
		return [3]f32{0.86, 0.82, 0.74} * (0.85 + 0.25 * art_noise(a * 0.9, b * 0.25, seed + 5) + 0.06 * fine), true, 0
	case .Wood, .Wood_Light:
		base := m == .Wood ? [3]f32{0.44, 0.28, 0.14} : [3]f32{0.66, 0.48, 0.28}
		k := 0.80 + 0.30 * art_noise(a * 0.8, b * 0.07, seed + 5) + 0.06 * fine
		return base * k, true, 0.05
	case .Log_End:
		k := 0.86 + 0.14 * math.sin(a * 1.7)
		return [3]f32{0.78, 0.60, 0.36} * k, true, 0
	case .Bark:
		k := 0.75 + 0.40 * art_noise(a * 0.5, b * 0.12, seed + 13) + 0.06 * fine
		return [3]f32{0.42, 0.33, 0.24} * k, true, 0
	case .Thatch:
		k := 0.70 + 0.45 * art_noise(a * 0.9, b * 0.12, seed + 9) + 0.06 * fine
		if b / 9 - math.floor(b / 9) > 0.84 { k *= 0.74 }
		return [3]f32{0.76, 0.61, 0.30} * k, true, 0.05
	case .Stone:
		v, joint := art_blocks(a, b, 15, 9, 0.13, seed + 17)
		if joint { return {0.30, 0.29, 0.28}, true, 0 }
		k := 0.68 + 0.42 * v + 0.06 * fine
		return {0.58 * k, 0.57 * k, 0.54 * k}, true, 0.1
	case .Sandstone:
		v, joint := art_blocks(a, b, 11, 7, 0.14, seed + 19)
		if joint { return {0.38, 0.34, 0.24}, true, 0 }
		k := 0.68 + 0.42 * v + 0.06 * fine
		col = {0.76 * k, 0.69 * k, 0.50 * k}
		if art_noise(a * 0.15, b * 0.15, seed + 23) > 0.72 { col = {0.42 * k, 0.55 * k, 0.28 * k} }
		return col, true, 0.05
	case .Plaster:
		return [3]f32{0.88, 0.80, 0.63} * (0.90 + 0.12 * soft + 0.04 * fine), true, 0.05
	case .Clay:
		return [3]f32{0.66, 0.41, 0.26} * (0.85 + 0.2 * soft + 0.05 * fine), true, 0.1
	case .Hole:
		return {0.09, 0.07, 0.06}, false, 0
	case .Fire:
		return {1.0, 0.62 + 0.3 * (fine + 0.5), 0.18}, false, 0
	case .Water:
		k := 0.9 + 0.2 * art_noise(a * 0.4, b * 0.9, seed + 29)
		return [3]f32{0.20, 0.42, 0.62} * k, true, 0.9
	case .Bone:
		return [3]f32{0.91, 0.87, 0.75} * (0.92 + 0.08 * soft), true, 0.2
	case .Metal:
		return [3]f32{0.42, 0.43, 0.47} * (0.9 + 0.1 * soft), true, 0.9
	case .Red:
		return [3]f32{0.72, 0.15, 0.11} * (0.92 + 0.08 * soft), true, 0.1
	case .Turquoise:
		return [3]f32{0.12, 0.60, 0.56} * (0.92 + 0.08 * soft), true, 0.2
	case .Yellow:
		return [3]f32{0.90, 0.70, 0.18} * (0.92 + 0.08 * soft), true, 0.1
	case .Black:
		return {0.13, 0.11, 0.10}, true, 0.1
	case .White:
		return [3]f32{0.93, 0.91, 0.86} * (0.95 + 0.05 * soft), true, 0.1
	case .Leaf:
		return [3]f32{0.22, 0.50, 0.18} * (0.75 + 0.4 * art_noise(a * 0.5, b * 0.5, seed + 31)), true, 0.1
	case .Grain:
		return [3]f32{0.88, 0.73, 0.34} * (0.75 + 0.35 * art_noise(a * 1.2, b * 0.15, seed + 37)), true, 0.05
	case .Rope:
		return {0.62, 0.52, 0.34}, true, 0
	case .Reed:
		// Woven reed mats in rows, stitched.
		row := b / 8 - math.floor(b / 8)
		k := 0.80 + 0.30 * art_noise(a * 0.7, b * 0.2, seed + 41) + 0.06 * fine
		if row < 0.18 { k *= 0.55 }
		if a / 6 - math.floor(a / 6) < 0.12 { k *= 0.85 }
		return [3]f32{0.66, 0.55, 0.33} * k, true, 0.05
	}
	return {1, 0, 1}, true, 0
}

ART_LIGHT :: [3]f32{-0.60, 0.70, 0.38}
ART_VIEW :: [3]f32{0, 0.447, 0.894}

art_shade :: proc(col: [3]f32, n: [3]f32, lit: bool, gloss: f32) -> [3]f32 {
	if !lit { return col }
	light := art_norm(ART_LIGHT)
	diffuse := max(0, art_dot(n, light))
	half := art_norm(light + ART_VIEW)
	spec := math.pow(max(0, art_dot(n, half)), 24) * gloss * 0.55
	// Strong light and a cool fill in the shade, as the game's pictures.
	k := 0.26 + 0.95 * diffuse
	return col * k + spec + [3]f32{0.02, 0.05, 0.11} * (1 - diffuse)
}

// art_splat paints one surface sample: the nearest surface to the viewer
// keeps the pixel; every sample above the ground marks its shadow.
art_splat :: proc(c: ^Art_Canvas, p_in, n: [3]f32, m: Art_Material, a, b: f32, shadows := true) {
	p := p_in
	if c.scale > 0 { p = c.pivot + (p - c.pivot) * c.scale }
	sx := f32(ART_ANCHOR_X) + p.x
	sy := f32(ART_ANCHOR_Y) + p.z * ART_SQUASH - p.y
	ix, iy := int(math.floor(sx)), int(math.floor(sy))
	if ix >= 0 && iy >= 0 && ix < ART_W && iy < ART_H {
		i := iy * ART_W + ix
		near := p.y * ART_SQUASH + p.z
		if !c.filled[i] || near >= c.depth[i] {
			facing := n
			if art_dot(facing, ART_VIEW) < 0 { facing = -facing }
			col, lit, gloss := art_material(c, m, a, b)
			c.rgb[i] = art_shade(col, facing, lit, gloss)
			c.depth[i] = near
			c.filled[i] = true
		}
	}
	if shadows && p.y > 0.5 {
		gx := f32(ART_ANCHOR_X) + p.x + p.y * ART_SHADOW_X
		gy := f32(ART_ANCHOR_Y) + (p.z + p.y * ART_SHADOW_Z) * ART_SQUASH
		jx, jy := int(math.floor(gx)), int(math.floor(gy))
		if jx >= 0 && jy >= 0 && jx < ART_W && jy < ART_H { c.shadow[jy * ART_W + jx] = true }
	}
}

// Samples per pixel of surface along each direction.
ART_DENSITY :: f32(1.9)

art_steps :: proc(length: f32) -> int { return max(int(abs(length) * ART_DENSITY), 1) + 1 }

// art_dome: the upper part of an ellipsoid on the ground at (x, z) (from
// elevation phi0 to phi1, 0 the equator), rx and rz across, h high, raised y0.
art_dome :: proc(c: ^Art_Canvas, x, z, rx, rz, h: f32, m: Art_Material, y0: f32 = 0, phi0: f32 = 0, phi1: f32 = math.PI / 2) {
	around := art_steps(2 * math.PI * max(rx, rz))
	up := art_steps((phi1 - phi0) * max(rx, rz, h))
	for j in 0 ..= up {
		phi := phi0 + (phi1 - phi0) * f32(j) / f32(up)
		cp, sp := math.cos(phi), math.sin(phi)
		for i in 0 ..< around {
			theta := 2 * math.PI * f32(i) / f32(around)
			ct, st := math.cos(theta), math.sin(theta)
			p := [3]f32{x + rx * cp * ct, y0 + h * sp, z + rz * cp * st}
			n := art_norm({cp * ct / rx, sp / h, cp * st / rz})
			art_splat(c, p, n, m, theta * (rx + rz) * 0.5 * cp, phi * (rx + h) * 0.5)
		}
	}
}

// art_cylinder: an upright elliptic cylinder, with a lid of `lid` unless nil.
art_cylinder :: proc(c: ^Art_Canvas, x, z, rx, rz, y0, h: f32, m: Art_Material, lid: Maybe(Art_Material) = nil) {
	around := art_steps(2 * math.PI * max(rx, rz))
	up := art_steps(h)
	for j in 0 ..= up {
		y := y0 + h * f32(j) / f32(up)
		for i in 0 ..< around {
			theta := 2 * math.PI * f32(i) / f32(around)
			ct, st := math.cos(theta), math.sin(theta)
			art_splat(c, {x + rx * ct, y, z + rz * st}, art_norm({ct / rx, 0, st / rz}), m, theta * (rx + rz) * 0.5, y - y0)
		}
	}
	if top, has := lid.?; has { art_disc(c, x, z, rx, rz, y0 + h, top) }
}

// art_disc: a flat ring or disc at height y, from the fraction `inner` of the
// radius out.
art_disc :: proc(c: ^Art_Canvas, x, z, rx, rz, y: f32, m: Art_Material, inner: f32 = 0) {
	around := art_steps(2 * math.PI * max(rx, rz))
	out := art_steps(max(rx, rz))
	for j in 0 ..= out {
		r := inner + (1 - inner) * f32(j) / f32(out)
		for i in 0 ..< around {
			theta := 2 * math.PI * f32(i) / f32(around)
			art_splat(c, {x + rx * r * math.cos(theta), y, z + rz * r * math.sin(theta)}, {0, 1, 0}, m, r * max(rx, rz), theta * max(rx, rz))
		}
	}
}

// art_cone: a cone on the ground ring at (x, z) raised y0, h high, from the
// fraction t0 of its height to t1 (a band, or a frustum).
art_cone :: proc(c: ^Art_Canvas, x, z, rx, rz, y0, h: f32, m: Art_Material, t0: f32 = 0, t1: f32 = 1) {
	around := art_steps(2 * math.PI * max(rx, rz))
	slant := math.sqrt(h * h + max(rx, rz) * max(rx, rz))
	up := art_steps((t1 - t0) * slant)
	radius := (rx + rz) * 0.5
	for j in 0 ..= up {
		t := t0 + (t1 - t0) * f32(j) / f32(up)
		for i in 0 ..< around {
			theta := 2 * math.PI * f32(i) / f32(around)
			ct, st := math.cos(theta), math.sin(theta)
			p := [3]f32{x + rx * (1 - t) * ct, y0 + h * t, z + rz * (1 - t) * st}
			art_splat(c, p, art_norm({ct, radius / h, st}), m, theta * radius, t * slant)
		}
	}
}

// art_quad: the panel p0 + s du + t dv (s, t in 0..1); with `triangle` only
// s + t <= 1.
art_quad :: proc(c: ^Art_Canvas, p0, du, dv: [3]f32, m: Art_Material, triangle := false, shadows := true) {
	lu := math.sqrt(art_dot(du, du))
	lv := math.sqrt(art_dot(dv, dv))
	nu, nv := art_steps(lu), art_steps(lv)
	n := art_norm(art_cross(du, dv))
	for j in 0 ..= nv {
		t := f32(j) / f32(nv)
		for i in 0 ..= nu {
			s := f32(i) / f32(nu)
			if triangle && s + t > 1 { continue }
			art_splat(c, p0 + du * s + dv * t, n, m, s * lu, t * lv, shadows)
		}
	}
}

// art_box: a box from (x0, y0, z0) to (x1, y1, z1) without its floor.
art_box :: proc(c: ^Art_Canvas, x0, y0, z0, x1, y1, z1: f32, m: Art_Material, top: Maybe(Art_Material) = nil) {
	lid := top.? or_else m
	art_quad(c, {x0, y1, z0}, {x1 - x0, 0, 0}, {0, 0, z1 - z0}, lid)
	art_quad(c, {x0, y0, z1}, {x1 - x0, 0, 0}, {0, y1 - y0, 0}, m)
	art_quad(c, {x0, y0, z0}, {x1 - x0, 0, 0}, {0, y1 - y0, 0}, m)
	art_quad(c, {x0, y0, z0}, {0, 0, z1 - z0}, {0, y1 - y0, 0}, m)
	art_quad(c, {x1, y0, z0}, {0, 0, z1 - z0}, {0, y1 - y0, 0}, m)
}

// art_frustum: a block whose walls lean in by `inset` on each side up to its
// top (a stepped platform's tier, a hip roof when the top is a ridge).
art_frustum :: proc(c: ^Art_Canvas, x0, z0, x1, z1, y0, h, inset: f32, m: Art_Material, top: Maybe(Art_Material) = nil) {
	ix0, ix1 := x0 + inset, x1 - inset
	iz0, iz1 := z0 + inset, z1 - inset
	if ix1 < ix0 { ix0, ix1 = (x0 + x1) / 2, (x0 + x1) / 2 }
	if iz1 < iz0 { iz0, iz1 = (z0 + z1) / 2, (z0 + z1) / 2 }
	y1 := y0 + h
	art_face :: proc(c: ^Art_Canvas, a, b, cc, d: [3]f32, m: Art_Material) {
		// The quad a b c d (bottom two first) as two triangles.
		art_quad(c, a, b - a, d - a, m, true)
		art_quad(c, cc, d - cc, b - cc, m, true)
	}
	art_face(c, {x0, y0, z1}, {x1, y0, z1}, {ix1, y1, iz1}, {ix0, y1, iz1}, m)
	art_face(c, {x1, y0, z0}, {x0, y0, z0}, {ix0, y1, iz0}, {ix1, y1, iz0}, m)
	art_face(c, {x0, y0, z0}, {x0, y0, z1}, {ix0, y1, iz1}, {ix0, y1, iz0}, m)
	art_face(c, {x1, y0, z1}, {x1, y0, z0}, {ix1, y1, iz0}, {ix1, y1, iz1}, m)
	if lid, has := top.?; has && ix1 > ix0 && iz1 > iz0 {
		art_quad(c, {ix0, y1, iz0}, {ix1 - ix0, 0, 0}, {0, 0, iz1 - iz0}, lid)
	}
}

// art_hip_roof: a thatched roof over the rectangle, rising h to a ridge
// along its longer side.
art_hip_roof :: proc(c: ^Art_Canvas, x0, z0, x1, z1, y0, h: f32) {
	art_frustum(c, x0, z0, x1, z1, y0, h, min(x1 - x0, z1 - z0) / 2, .Thatch)
}

// art_tube: a round pole or log from p0 to p1, with end caps of `ends`
// unless nil.
art_tube :: proc(c: ^Art_Canvas, p0, p1: [3]f32, r: f32, m: Art_Material, ends: Maybe(Art_Material) = nil) {
	axis := p1 - p0
	length := math.sqrt(art_dot(axis, axis))
	if length <= 0 { return }
	dir := axis / length
	up := abs(dir.y) < 0.9 ? [3]f32{0, 1, 0} : [3]f32{1, 0, 0}
	u := art_norm(art_cross(dir, up))
	v := art_cross(dir, u)
	around := art_steps(2 * math.PI * r) + 4
	along := art_steps(length)
	for j in 0 ..= along {
		t := f32(j) / f32(along)
		for i in 0 ..< around {
			theta := 2 * math.PI * f32(i) / f32(around)
			n := u * math.cos(theta) + v * math.sin(theta)
			art_splat(c, p0 + axis * t + n * r, n, m, theta * r, t * length)
		}
	}
	if cap, has := ends.?; has {
		rings := art_steps(r)
		for e in 0 ..< 2 {
			centre := e == 0 ? p0 : p1
			normal := e == 0 ? -dir : dir
			for j in 0 ..= rings {
				rr := r * f32(j) / f32(rings)
				for i in 0 ..< around {
					theta := 2 * math.PI * f32(i) / f32(around)
					art_splat(c, centre + (u * math.cos(theta) + v * math.sin(theta)) * rr, normal, cap, rr, theta)
				}
			}
		}
	}
}

// art_vault: half of a lying cylinder along x from x0 to x1 (a vaulted hall),
// rz deep and h high, with its two ends closed.
art_vault :: proc(c: ^Art_Canvas, x0, x1, z, rz, h: f32, m: Art_Material) {
	around := art_steps(math.PI * max(rz, h))
	along := art_steps(x1 - x0)
	for j in 0 ..= along {
		x := x0 + (x1 - x0) * f32(j) / f32(along)
		for i in 0 ..= around {
			theta := math.PI * f32(i) / f32(around)
			ct, st := math.cos(theta), math.sin(theta)
			art_splat(c, {x, h * st, z + rz * ct}, art_norm({0, st / h, ct / rz}), m, x - x0, theta * (rz + h) * 0.5)
		}
	}
	rings := art_steps(max(rz, h))
	for e in 0 ..< 2 {
		x := e == 0 ? x0 : x1
		for j in 0 ..= rings {
			r := f32(j) / f32(rings)
			for i in 0 ..= around {
				theta := math.PI * f32(i) / f32(around)
				art_splat(c, {x, h * r * math.sin(theta), z + rz * r * math.cos(theta)}, {e == 0 ? -1 : 1, 0, 0}, m, z + rz * r * math.cos(theta), h * r * math.sin(theta))
			}
		}
	}
}

// art_vault_band: the part of a vault's curve from angle theta0 to theta1 (0
// at its front foot, pi/2 its crown), without ends: snow on its crown.
art_vault_band :: proc(c: ^Art_Canvas, x0, x1, z, rz, h, theta0, theta1: f32, m: Art_Material) {
	around := art_steps((theta1 - theta0) * max(rz, h))
	along := art_steps(x1 - x0)
	for j in 0 ..= along {
		x := x0 + (x1 - x0) * f32(j) / f32(along)
		for i in 0 ..= around {
			theta := theta0 + (theta1 - theta0) * f32(i) / f32(around)
			ct, st := math.cos(theta), math.sin(theta)
			art_splat(c, {x, h * st, z + rz * ct}, art_norm({0, st / h, ct / rz}), m, x - x0, theta * (rz + h) * 0.5)
		}
	}
}

// art_door: a dark rounded opening on a wall facing the viewer, standing on
// the ground at (x, z).
art_door :: proc(c: ^Art_Canvas, x, z, w, h: f32) {
	art_dome(c, x, z, w / 2, 1.5, h, .Hole, 0, 0, math.PI / 2)
}

// art_finish turns the painted canvas into an image: an outline where the
// picture meets the background, a darker line behind every nearer edge, the
// colours stepped with an ordered dither like an 8-bit palette, and the cast
// shadow; cropped to what was painted. The hotspot is the image's top-left
// corner from the anchor.
art_finish :: proc(c: ^Art_Canvas) -> (image: rl.Image, hotspot: Terrain_Point, ok: bool) {
	BAYER := [16]f32{0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5}
	LEVELS :: f32(22)
	x0, y0, x1, y1 := ART_W, ART_H, -1, -1
	for y in 0 ..< ART_H {
		for x in 0 ..< ART_W {
			i := y * ART_W + x
			if !c.filled[i] && !c.shadow[i] { continue }
			x0, y0, x1, y1 = min(x0, x), min(y0, y), max(x1, x), max(y1, y)
		}
	}
	if x1 < x0 { return }
	// Close the shadow's pinholes and soften its edge by one pixel.
	shadow := make([]bool, ART_W * ART_H, context.temp_allocator)
	for y in 1 ..< ART_H - 1 {
		for x in 1 ..< ART_W - 1 {
			i := y * ART_W + x
			n := 0
			for d in ([4]int{-1, 1, -ART_W, ART_W}) { if c.shadow[i + d] { n += 1 } }
			shadow[i] = c.shadow[i] || n >= 2
		}
	}
	x0, y0 = max(x0 - 1, 0), max(y0 - 1, 0)
	x1, y1 = min(x1 + 1, ART_W - 1), min(y1 + 1, ART_H - 1)
	w, h := x1 - x0 + 1, y1 - y0 + 1
	image = rl.GenImageColor(i32(w), i32(h), rl.BLANK)
	pixels := ([^]rl.Color)(image.data)[:w * h]
	for y in y0 ..= y1 {
		for x in x0 ..= x1 {
			i := y * ART_W + x
			out := &pixels[(y - y0) * w + (x - x0)]
			if !c.filled[i] {
				if shadow[i] { out^ = rl.Color{0, 0, 0, 96} }
				continue
			}
			col := c.rgb[i]
			edge := false
			behind := false
			for d in ([4]int{-1, 1, -ART_W, ART_W}) {
				j := i + d
				if j < 0 || j >= ART_W * ART_H || !c.filled[j] { edge = true; continue }
				if c.depth[j] - c.depth[i] > 7 { behind = true }
			}
			if edge { col *= 0.45 } else if behind { col *= 0.62 }
			dither := (BAYER[(y & 3) * 4 + (x & 3)] + 0.5) / 16
			rgb: [3]u8
			for k in 0 ..< 3 {
				v := clamp(col[k], 0, 1)
				rgb[k] = u8(clamp(math.floor(v * LEVELS + dither) / LEVELS, 0, 1) * 255)
			}
			out^ = rl.Color{rgb[0], rgb[1], rgb[2], 255}
		}
	}
	return image, Terrain_Point{x = x0 - ART_ANCHOR_X, y = y0 - ART_ANCHOR_Y}, true
}

// paint_house_art paints the tribe's building for a Viking house (of the
// role) on its lot: the well, school and Inuit barracks as whole designs, the
// homes by size, and every workplace as the tribe's building for its role
// with the props of its own trade in the yard.
paint_house_art :: proc(tribe: int, role: Tribe_House_Role, viking: string, lot: Art_Lot) -> (image: rl.Image, hotspot: Terrain_Point, ok: bool) {
	if tribe < 2 || tribe > 4 { return }
	c := art_canvas_make(u32(house_art_key(tribe, viking)) * 2654435761 + 12345, context.temp_allocator)
	#partial switch role {
	case .Well, .School:
		art_whole(&c, tribe, role, lot)
	case .Barracks:
		if tribe == 3 {
			art_inuit(&c, role, lot)
		} else {
			art_base(&c, tribe, role, lot)
			art_props(&c, viking, lot)
		}
	case .Small_Home, .Home, .Big_Home:
		art_home(&c, tribe, role, lot)
	case:
		art_base(&c, tribe, role, lot)
		art_props(&c, viking, lot)
	}
	return art_finish(&c)
}

art_whole :: proc(c: ^Art_Canvas, tribe: int, role: Tribe_House_Role, lot: Art_Lot) {
	switch tribe {
	case 2: art_maya(c, role, lot)
	case 3: art_inuit(c, role, lot)
	case 4: art_natives(c, role, lot)
	}
}

// art_tipi: a hide tipi with a painted band, poles out of its top and its
// door towards the entry.
art_tipi :: proc(c: ^Art_Canvas, x, z, r, h: f32, band: Art_Material, door_x, door_z: f32) {
	art_cone(c, x, z, r, r * 1.2, 0, h, .Hide_Light)
	art_cone(c, x, z, r + 0.6, r * 1.2 + 0.6, 0, h, band, 0.18, 0.26)
	art_cone(c, x, z, r + 0.6, r * 1.2 + 0.6, 0, h, .Black, 0.55, 0.58)
	for k in 0 ..< 5 {
		theta := f32(k) * 1.26 + 0.4
		art_tube(c, {x + math.cos(theta) * 2, h - 4, z + math.sin(theta) * 2}, {x + math.cos(theta) * 7, h + 12, z + math.sin(theta) * 7}, 1, .Wood)
	}
	fz := z + r * 1.2 * 0.92
	fx := x + clamp(door_x - x, -r * 0.3, r * 0.3)
	art_quad(c, {fx - 6, 0.5, fz + 1}, {12, 0, 0}, {6, h * 0.32, -r * 0.35}, .Hole, true)
	_ = door_z
}

// art_lodge: a long lodge of reed mats with a bark crown.
art_lodge :: proc(c: ^Art_Canvas, x, z, rx, rz, h, door_x: f32) {
	art_dome(c, x, z, rx, rz, h, .Reed)
	art_dome(c, x, z, rx + 0.8, rz + 0.8, h + 0.8, .Bark, 0, 1.2)
	art_tube(c, {x - 4, h - 2, z}, {x - 8, h + 12, z}, 1, .Wood)
	art_tube(c, {x + 4, h - 2, z}, {x + 9, h + 11, z}, 1, .Wood)
	art_door(c, clamp(door_x, x - rx * 0.5, x + rx * 0.5), z + rz, 14, 22)
}

// art_maya_hut: a sandstone hut with a red band and a thatched hip roof.
art_maya_hut :: proc(c: ^Art_Canvas, x0, z0, x1, z1, h, door_x: f32) {
	art_frustum(c, x0, z0, x1, z1, 0, h, 4, .Sandstone)
	art_box(c, x0 + 3, h - 8, z1 - 3.5, x1 - 3, h - 4, z1 - 3, .Red)
	art_hip_roof(c, x0 - 6, z0 - 6, x1 + 6, z1 + 6, h, h * 0.9)
	art_door(c, clamp(door_x, x0 + 12, x1 - 12), z1 - 4, 14, 22)
}

// The yard: where a workplace's props stand, round its main building.
Art_Yard :: struct {
	a, b, c: [2]f32, // front right, front left, back right
}

art_yard :: proc(lot: Art_Lot) -> Art_Yard {
	cx, cz, hx, hz := art_lot_frame(lot)
	return Art_Yard{a = {cx + hx * 0.62, cz + hz * 0.4}, b = {cx - hx * 0.62, cz + hz * 0.62}, c = {cx + hx * 0.66, cz - hz * 0.2}}
}

// art_base: the tribe's building for the role, at the back left of the lot.
art_base :: proc(c: ^Art_Canvas, tribe: int, role: Tribe_House_Role, lot: Art_Lot) {
	cx, cz, hx, hz := art_lot_frame(lot)
	dx, dz := lot.door_x, lot.door_z
	bx, bz := cx - hx * 0.2, cz - hz * 0.3
	big := role == .Store || role == .Barracks
	switch tribe {
	case 3:
		if role == .Metal {
			art_igloo(c, bx, bz, hx * 0.5, hz * 0.48, 38, dx, dz, .Stone)
			art_cylinder(c, bx + hx * 0.3, bz - hz * 0.25, 7, 8, 24, 26, .Stone)
			art_disc(c, bx + hx * 0.3, bz - hz * 0.25, 5, 6, 50.5, .Fire)
		} else {
			s := f32(big ? 0.58 : 0.5)
			art_igloo(c, bx, bz, hx * s, hz * s, big ? 44 : 38, dx, dz)
		}
	case 2:
		w := f32(big ? 0.55 : 0.48)
		art_maya_hut(c, bx - hx * w, bz - hz * 0.35, bx + hx * w, bz + hz * 0.45, big ? 36 : 32, dx)
		if role == .Metal {
			art_cylinder(c, bx + hx * 0.3, bz - hz * 0.3, 5, 6, 0, 70, .Clay)
			art_disc(c, bx + hx * 0.3, bz - hz * 0.3, 4, 5, 70.5, .Fire)
		}
	case 4:
		#partial switch role {
		case .Craft, .Metal, .Store, .Barracks:
			art_lodge(c, bx, bz, hx * 0.55, hz * 0.4, 42, dx)
			if role == .Metal {
				art_cylinder(c, bx + hx * 0.35, bz - hz * 0.2, 5, 6, 0, 52, .Stone)
				art_disc(c, bx + hx * 0.35, bz - hz * 0.2, 4, 5, 52.5, .Fire)
			}
		case:
			band := Art_Material.Red
			#partial switch role {
			case .Wood: band = .Turquoise
			case .Hunt: band = .Black
			case .Field: band = .Yellow
			case .Mine: band = .Red
			}
			art_tipi(c, bx, bz, hx * 0.42, 62, band, dx, dz)
		}
	}
}

// art_home: the tribe's dwelling by size.
art_home :: proc(c: ^Art_Canvas, tribe: int, role: Tribe_House_Role, lot: Art_Lot) {
	cx, cz, hx, hz := art_lot_frame(lot)
	dx, dz := lot.door_x, lot.door_z
	switch tribe {
	case 3:
		// Two joined igloos for a home, three for a big home.
		art_igloo(c, cx - hx * 0.15, cz - hz * 0.25, hx * 0.5, hz * 0.48, 40, dx, dz)
		art_igloo(c, cx + hx * 0.5, cz - hz * 0.4, hx * 0.32, hz * 0.32, 28, cx + hx * 0.6, cz)
		if role == .Big_Home { art_igloo(c, cx - hx * 0.65, cz - hz * 0.5, hx * 0.3, hz * 0.3, 26, cx - hx * 0.7, cz) }
		art_tube(c, {cx - hx * 0.7, 0, cz + hz * 0.5}, {cx - hx * 0.7, 30, cz + hz * 0.5}, 1.3, .Wood)
		art_tube(c, {cx - hx * 0.4, 0, cz + hz * 0.5}, {cx - hx * 0.4, 30, cz + hz * 0.5}, 1.3, .Wood)
		art_quad(c, {cx - hx * 0.7, 28, cz + hz * 0.5}, {hx * 0.3, 0, 0}, {0, -16, 0}, .Fur)
	case 2:
		art_maya_hut(c, cx - hx * 0.6, cz - hz * 0.6, cx + hx * 0.3, cz + hz * 0.2, 32, dx)
		if role == .Big_Home { art_maya_hut(c, cx + hx * 0.35, cz - hz * 0.55, cx + hx * 0.85, cz - hz * 0.05, 26, cx + hx * 0.6) }
		art_dome(c, cx + hx * 0.6, cz + hz * 0.55, 9, 9, 14, .Leaf, 0, -0.3)
	case 4:
		// A big lodge and a tipi beside it.
		art_lodge(c, cx - hx * 0.25, cz - hz * 0.3, hx * 0.5, hz * 0.38, 40, dx)
		art_tipi(c, cx + hx * 0.55, cz - hz * 0.2, hx * 0.3, 50, .Turquoise, cx + hx * 0.55, cz)
		if role == .Big_Home { art_tipi(c, cx - hx * 0.7, cz + hz * 0.35, hx * 0.25, 44, .Red, cx - hx * 0.7, cz + hz * 0.6) }
		art_disc(c, cx + hx * 0.2, cz + hz * 0.6, 7, 8, 0.5, .Stone)
		art_dome(c, cx + hx * 0.2, cz + hz * 0.6, 4, 4, 5, .Fire, 0.5)
	}
}

// ---------------------------------------------------------------- props

art_planks :: proc(c: ^Art_Canvas, x, z: f32) {
	for k in 0 ..< 4 {
		y := f32(k) * 2.4
		art_box(c, x - 14 + f32(k & 1), y, z - 5, x + 14 + f32(k & 1), y + 2, z + 5, .Wood_Light)
	}
}

art_sawhorse :: proc(c: ^Art_Canvas, x, z: f32) {
	for side in ([2]f32{-1, 1}) {
		art_tube(c, {x + side * 10, 0, z - 4}, {x + side * 10, 12, z}, 1, .Wood)
		art_tube(c, {x + side * 10, 0, z + 4}, {x + side * 10, 12, z}, 1, .Wood)
	}
	art_tube(c, {x - 14, 12, z}, {x + 14, 12, z}, 2.5, .Bark, .Log_End)
}

art_table :: proc(c: ^Art_Canvas, x, z: f32, top: Art_Material = .Wood_Light) {
	for leg in ([4][2]f32{{-9, -5}, {9, -5}, {-9, 5}, {9, 5}}) {
		art_tube(c, {x + leg.x, 0, z + leg.y}, {x + leg.x, 9, z + leg.y}, 1, .Wood)
	}
	art_box(c, x - 11, 9, z - 7, x + 11, 11, z + 7, top)
}

art_chair :: proc(c: ^Art_Canvas, x, z: f32) {
	art_box(c, x - 4, 5, z - 4, x + 4, 6.5, z + 4, .Wood_Light)
	for leg in ([4][2]f32{{-3.5, -3.5}, {3.5, -3.5}, {-3.5, 3.5}, {3.5, 3.5}}) {
		art_tube(c, {x + leg.x, 0, z + leg.y}, {x + leg.x, 5, z + leg.y}, 0.7, .Wood)
	}
	art_box(c, x - 4, 6.5, z - 4.5, x + 4, 14, z - 3.5, .Wood_Light)
}

// art_rack: a frame of two posts and a bar, `w` wide and `h` high.
art_rack :: proc(c: ^Art_Canvas, x, z, w, h: f32) {
	art_tube(c, {x - w / 2, 0, z}, {x - w / 2, h, z}, 1.4, .Wood)
	art_tube(c, {x + w / 2, 0, z}, {x + w / 2, h, z}, 1.4, .Wood)
	art_tube(c, {x - w / 2 - 2, h, z}, {x + w / 2 + 2, h, z}, 1.2, .Wood_Light)
}

art_bows :: proc(c: ^Art_Canvas, x, z: f32) {
	art_rack(c, x, z, 30, 26)
	for k in 0 ..< 3 {
		bx := x - 9 + f32(k) * 9
		art_tube(c, {bx, 25, z + 1}, {bx - 3, 14, z + 1}, 0.9, .Wood)
		art_tube(c, {bx - 3, 14, z + 1}, {bx, 3, z + 1}, 0.9, .Wood)
		art_tube(c, {bx, 25, z + 1.5}, {bx, 3, z + 1.5}, 0.3, .White)
	}
}

art_target :: proc(c: ^Art_Canvas, x, z: f32) {
	art_tube(c, {x, 0, z}, {x, 10, z}, 1.2, .Wood)
	rings := [3]Art_Material{.White, .Red, .Yellow}
	for k in 0 ..< 3 {
		r := f32(9 - k * 3)
		art_dome(c, x, z + 0.5 + f32(k) * 0.5, r, 0.6, r, rings[k], 10, -math.PI / 2, math.PI / 2)
	}
}

art_spears :: proc(c: ^Art_Canvas, x, z: f32) {
	art_rack(c, x, z, 26, 18)
	for k in 0 ..< 5 {
		sx := x - 10 + f32(k) * 5
		art_tube(c, {sx, 0, z + 1}, {sx + 2, 34, z + 1}, 0.8, .Wood_Light)
		art_cone(c, sx + 2, z + 1, 1.6, 1.6, 34, 6, .Metal)
	}
}

art_swords :: proc(c: ^Art_Canvas, x, z: f32) {
	art_rack(c, x, z, 28, 20)
	for k in 0 ..< 4 {
		sx := x - 9 + f32(k) * 6
		art_quad(c, {sx - 1, 2, z + 1}, {2, 0, 0}, {0, 22, 0}, .Metal)
		art_box(c, sx - 3.5, 22, z, sx + 3.5, 23.5, z + 2, .Yellow)
	}
}

art_shields :: proc(c: ^Art_Canvas, x, z: f32) {
	art_rack(c, x, z, 34, 22)
	colours := [3]Art_Material{.Red, .Turquoise, .Yellow}
	for k in 0 ..< 3 {
		sx := x - 11 + f32(k) * 11
		art_dome(c, sx, z + 1.5, 5.5, 1.5, 6.5, colours[k], 12, -math.PI / 2, math.PI / 2)
		art_dome(c, sx, z + 2.5, 1.6, 1, 1.6, .Metal, 12, -math.PI / 2, math.PI / 2)
	}
}

art_anvil :: proc(c: ^Art_Canvas, x, z: f32) {
	art_cylinder(c, x, z, 6, 7, 0, 8, .Bark, .Log_End)
	art_box(c, x - 8, 8, z - 3.5, x + 8, 13, z + 3.5, .Metal)
	art_cone(c, x + 9, z, 3, 3, 10.5, 0, .Metal)
}

art_forge :: proc(c: ^Art_Canvas, x, z: f32) {
	art_box(c, x - 12, 0, z - 9, x + 12, 12, z + 8, .Stone)
	art_quad(c, {x - 7, 2, z + 8.5}, {14, 0, 0}, {0, 8, 0}, .Fire)
	art_cylinder(c, x + 6, z - 5, 4, 4, 12, 16, .Stone)
}

art_furnace :: proc(c: ^Art_Canvas, x, z: f32) {
	art_cone(c, x, z, 12, 14, 0, 44, .Stone, 0, 0.62)
	art_disc(c, x, z, 4.5, 5.3, 27.5, .Fire)
	art_quad(c, {x - 4, 1, z + 13}, {8, 0, 0}, {0, 8, -2}, .Fire)
}

art_tool_rack :: proc(c: ^Art_Canvas, x, z: f32) {
	art_rack(c, x, z, 26, 24)
	for k in 0 ..< 4 {
		tx := x - 9 + f32(k) * 6
		art_tube(c, {tx, 4, z + 1}, {tx, 22, z + 1}, 0.8, .Wood_Light)
		if k & 1 == 0 {
			art_box(c, tx - 3, 3, z + 0.5, tx + 3, 7, z + 2, .Metal)
		} else {
			art_tube(c, {tx - 4, 20, z + 1}, {tx + 4, 21, z + 1}, 1, .Metal)
		}
	}
}

art_hide_frame :: proc(c: ^Art_Canvas, x, z: f32, m: Art_Material = .Hide) {
	art_rack(c, x, z, 24, 30)
	art_tube(c, {x - 14, 6, z}, {x + 14, 6, z}, 1, .Wood_Light)
	art_quad(c, {x - 10, 7, z + 0.6}, {20, 0, 0}, {0, 21, 0}, m)
}

art_boots :: proc(c: ^Art_Canvas, x, z: f32) {
	for k in 0 ..< 3 {
		bx := x + f32(k) * 7
		art_box(c, bx - 2, 0, z - 2, bx + 2, 7, z + 2, .Hide)
		art_box(c, bx - 2, 0, z + 2, bx + 2, 2.5, z + 6, .Hide)
	}
}

art_sheaves :: proc(c: ^Art_Canvas, x, z: f32) {
	for k in 0 ..< 3 {
		sx := x + f32(k - 1) * 9
		art_cone(c, sx, z + f32(k & 1) * 4, 4, 4, 0, 16, .Grain)
		art_cylinder(c, sx, z + f32(k & 1) * 4, 2.4, 2.4, 6, 1.5, .Rope)
	}
}

art_furrows :: proc(c: ^Art_Canvas, x, z: f32) {
	art_disc(c, x, z, 20, 26, 0.3, .Clay)
	for k in 0 ..< 5 {
		art_tube(c, {x - 16, 0.6, z - 18 + f32(k) * 9}, {x + 16, 0.6, z - 18 + f32(k) * 9}, 1.2, .Leaf)
	}
}

art_pen :: proc(c: ^Art_Canvas, x, z: f32) {
	corners := [4][2]f32{{-18, -16}, {18, -16}, {18, 16}, {-18, 16}}
	for k in 0 ..< 4 {
		a, b := corners[k], corners[(k + 1) % 4]
		art_tube(c, {x + a.x, 0, z + a.y}, {x + a.x, 10, z + a.y}, 1.2, .Wood)
		art_tube(c, {x + a.x, 8, z + a.y}, {x + b.x, 8, z + b.y}, 0.8, .Wood_Light)
		art_tube(c, {x + a.x, 4, z + a.y}, {x + b.x, 4, z + b.y}, 0.8, .Wood_Light)
	}
	for s in ([2][2]f32{{-6, -2}, {7, 5}}) {
		art_dome(c, x + s.x, z + s.y, 6, 5, 6, .Fur, 3, -0.6, math.PI / 2)
		art_dome(c, x + s.x + 6, z + s.y + 1, 2, 2, 2.4, .Black, 6, -math.PI / 2, math.PI / 2)
	}
}

art_baskets :: proc(c: ^Art_Canvas, x, z: f32, fill: Art_Material) {
	for k in 0 ..< 3 {
		bx := x + f32(k - 1) * 10
		art_cylinder(c, bx, z + f32(k & 1) * 3, 5, 5, 0, 7, .Thatch)
		art_dome(c, bx, z + f32(k & 1) * 3, 4.5, 4.5, 2.5, fill, 7)
	}
}

art_bush :: proc(c: ^Art_Canvas, x, z: f32, berries: bool) {
	art_dome(c, x, z, 9, 9, 12, .Leaf, 0, -0.3)
	if !berries { return }
	for k in 0 ..< 6 {
		theta := f32(k) * 1.05
		art_dome(c, x + math.cos(theta) * 6, z + math.sin(theta) * 6 + 2, 1.4, 1.4, 1.4, .Red, 7 + f32(k & 1) * 3, -math.PI / 2, math.PI / 2)
	}
}

art_herbs :: proc(c: ^Art_Canvas, x, z: f32) {
	art_rack(c, x, z, 28, 26)
	for k in 0 ..< 5 {
		art_cone(c, x - 11 + f32(k) * 5.5, z + 0.5, 2.5, 2.5, 26, -12, .Leaf)
	}
}

art_millstone :: proc(c: ^Art_Canvas, x, z: f32) {
	art_cylinder(c, x, z, 12, 13, 0, 5, .Stone, .Stone)
	art_cylinder(c, x, z, 10, 11, 5, 4, .Stone, .Stone)
	art_tube(c, {x, 9, z}, {x + 18, 10, z}, 1.2, .Wood)
}

art_sacks :: proc(c: ^Art_Canvas, x, z: f32) {
	for k in 0 ..< 3 {
		art_dome(c, x + f32(k - 1) * 8, z + f32(k & 1) * 4, 4.5, 4.5, 9, .Hide_Light, 0, -0.5)
	}
}

art_mine_mouth :: proc(c: ^Art_Canvas, x, z: f32) {
	art_dome(c, x, z, 20, 18, 22, .Stone, 0, -0.2)
	art_door(c, x, z + 15, 12, 13)
	art_tube(c, {x - 7, 0, z + 16}, {x - 7, 13, z + 16}, 1.4, .Wood)
	art_tube(c, {x + 7, 0, z + 16}, {x + 7, 13, z + 16}, 1.4, .Wood)
	art_tube(c, {x - 9, 13, z + 16}, {x + 9, 13, z + 16}, 1.4, .Wood)
}

art_cart :: proc(c: ^Art_Canvas, x, z: f32, load: Art_Material) {
	art_box(c, x - 9, 4, z - 5, x + 9, 11, z + 5, .Wood)
	art_dome(c, x, z, 7, 4, 4, load, 11)
	for side in ([2]f32{-1, 1}) {
		art_tube(c, {x + side * 6, 3.5, z + 5.5}, {x + side * 6, 3.5, z + 6.5}, 3.5, .Wood_Light, .Wood)
	}
}

art_nuggets :: proc(c: ^Art_Canvas, x, z: f32) {
	art_rocks(c, x, z, 10)
	for k in 0 ..< 5 {
		art_dome(c, x - 6 + f32(k) * 3, z + 6 - f32(k & 1) * 4, 1.8, 1.8, 1.8, .Yellow, 8 + f32(k & 1) * 4, -math.PI / 2, math.PI / 2)
	}
}

art_clay_pit :: proc(c: ^Art_Canvas, x, z: f32) {
	art_disc(c, x, z, 14, 16, 0.4, .Clay)
	art_disc(c, x, z, 9, 11, 0.6, .Water)
	for k in 0 ..< 3 {
		for j in 0 ..< 3 - k {
			bx := x + 22 + f32(j) * 6 + f32(k) * 3
			art_box(c, bx - 2.5, f32(k) * 3, z - 3, bx + 2.5, f32(k) * 3 + 3, z + 3, .Clay)
		}
	}
}

art_kiln :: proc(c: ^Art_Canvas, x, z: f32) {
	art_dome(c, x, z, 12, 13, 20, .Clay)
	art_door(c, x, z + 12, 7, 8)
	art_quad(c, {x - 3, 0.5, z + 12.6}, {6, 0, 0}, {0, 5, 0}, .Fire)
}

art_shelf_pots :: proc(c: ^Art_Canvas, x, z: f32) {
	art_box(c, x - 14, 0, z - 4, x + 14, 2, z + 4, .Wood)
	art_box(c, x - 14, 10, z - 4, x + 14, 12, z + 4, .Wood)
	art_tube(c, {x - 13, 0, z}, {x - 13, 12, z}, 1, .Wood)
	art_tube(c, {x + 13, 0, z}, {x + 13, 12, z}, 1, .Wood)
	art_pot(c, x - 7, z, 3.5)
	art_pot(c, x + 2, z, 3.5, .Red)
	art_pot(c, x - 2, z, 3, .Turquoise)
	art_pot(c, x + 8, z - 0.5, 3)
}

art_oven :: proc(c: ^Art_Canvas, x, z: f32) {
	art_dome(c, x, z, 14, 15, 18, .Stone)
	art_door(c, x, z + 14, 8, 8)
	art_quad(c, {x - 3.5, 0.5, z + 14.6}, {7, 0, 0}, {0, 5, 0}, .Fire)
	art_cylinder(c, x + 6, z - 6, 2.5, 2.5, 14, 10, .Stone)
}

art_loaves :: proc(c: ^Art_Canvas, x, z: f32) {
	art_table(c, x, z)
	for k in 0 ..< 3 {
		art_dome(c, x - 6 + f32(k) * 6, z, 2.6, 2, 2.4, .Clay, 11)
	}
}

art_barrels :: proc(c: ^Art_Canvas, x, z: f32) {
	for k in 0 ..< 3 {
		bx := x + f32(k - 1) * 10
		art_cylinder(c, bx, z + f32(k & 1) * 4, 5, 5, 0, 12, .Wood, .Wood_Light)
		art_cylinder(c, bx, z + f32(k & 1) * 4, 5.3, 5.3, 2.5, 1, .Metal)
		art_cylinder(c, bx, z + f32(k & 1) * 4, 5.3, 5.3, 8.5, 1, .Metal)
	}
}

art_vat :: proc(c: ^Art_Canvas, x, z: f32) {
	art_cylinder(c, x, z, 11, 12, 0, 13, .Wood)
	art_disc(c, x, z, 11, 12, 13, .Wood, 0.85)
	art_disc(c, x, z, 9.5, 10.5, 11, .Grain)
}

art_cloth :: proc(c: ^Art_Canvas, x, z: f32) {
	art_table(c, x, z)
	colours := [3]Art_Material{.Red, .Turquoise, .Yellow}
	for k in 0 ..< 3 {
		art_tube(c, {x - 9, 13 + f32(k) * 0.5, z - 4 + f32(k) * 4}, {x + 9, 13 + f32(k) * 0.5, z - 4 + f32(k) * 4}, 1.8, colours[k], colours[k])
	}
}

art_loom :: proc(c: ^Art_Canvas, x, z: f32) {
	art_rack(c, x, z, 22, 32)
	art_tube(c, {x - 12, 6, z}, {x + 12, 6, z}, 1.2, .Wood)
	art_quad(c, {x - 9, 8, z + 0.5}, {18, 0, 0}, {0, 8, 0}, .Red)
	art_quad(c, {x - 9, 16, z + 0.5}, {18, 0, 0}, {0, 7, 0}, .White)
	art_quad(c, {x - 9, 23, z + 0.5}, {18, 0, 0}, {0, 7, 0}, .Turquoise)
}

art_crates :: proc(c: ^Art_Canvas, x, z: f32) {
	art_box(c, x - 12, 0, z - 6, x, 11, z + 5, .Wood_Light)
	art_box(c, x + 1, 0, z - 4, x + 12, 9, z + 6, .Wood)
	art_box(c, x - 7, 11, z - 4, x + 3, 19, z + 4, .Wood_Light)
}

art_stall :: proc(c: ^Art_Canvas, x, z: f32) {
	art_table(c, x, z, .Wood)
	art_rack(c, x, z - 7, 26, 24)
	art_quad(c, {x - 15, 24, z - 7}, {30, 0, 0}, {0, -5, 14}, .Red)
	art_quad(c, {x - 15, 24.2, z - 6.5}, {30, 0, 0}, {0, -5, 14}, .Yellow, true)
	art_pot(c, x - 5, z, 2.5, .Yellow)
	art_dome(c, x + 4, z, 3, 3, 3, .Leaf, 11)
}

// art_props: what stands in a workplace's yard, by its trade.
art_props :: proc(c: ^Art_Canvas, viking: string, lot: Art_Lot) {
	y := art_yard(lot)
	a, b, k := y.a, y.b, y.c
	defer c.scale = 0
	A :: proc(c: ^Art_Canvas, p: [2]f32) -> [2]f32 { art_prop_at(c, p.x, p.y); return p }
	switch viking {
	case "woodworker_tent":
		p := A(c, a); art_log_pile(c, p.x, p.y, 4, 3)
		q := A(c, b); art_stump_axe(c, q.x, q.y)
	case "joiner_tent":
		p := A(c, a); art_planks(c, p.x, p.y)
		q := A(c, b); art_sawhorse(c, q.x, q.y)
	case "cabinetmaker_house":
		p := A(c, a); art_table(c, p.x, p.y); art_chair(c, p.x + 16, p.y + 4)
		q := A(c, b); art_planks(c, q.x, q.y)
	case "weaponsmithery_bows_house":
		p := A(c, a); art_bows(c, p.x, p.y)
		q := A(c, b); art_target(c, q.x, q.y)
	case "weaponsmithery_spears_house":
		p := A(c, a); art_spears(c, p.x, p.y)
		q := A(c, b); art_log_pile(c, q.x, q.y, 3, 2, 26, 2.5)
	case "hunter_tent":
		p := A(c, a); art_hide_frame(c, p.x, p.y)
		q := A(c, b); art_spears(c, q.x, q.y)
	case "shoemaker_house":
		p := A(c, a); art_hide_frame(c, p.x, p.y)
		q := A(c, b); art_boots(c, q.x - 7, q.y)
	case "coatcutter_house":
		p := A(c, a); art_hide_frame(c, p.x, p.y, .Fur)
		q := A(c, b); art_table(c, q.x, q.y, .Fur)
	case "fisher_tent":
		p := A(c, a); art_rack(c, p.x, p.y, 30, 24)
		q := A(c, b); art_baskets(c, q.x, q.y, .Water)
	case "farmer_tent":
		p := A(c, a); art_furrows(c, p.x, p.y)
		q := A(c, b); art_sheaves(c, q.x, q.y)
	case "shepherd_house":
		p := A(c, a); art_pen(c, p.x, p.y)
	case "berrycollector_house":
		p := A(c, a); art_bush(c, p.x, p.y, true)
		q := A(c, b); art_baskets(c, q.x, q.y, .Red)
	case "herb_house":
		p := A(c, a); art_herbs(c, p.x, p.y)
		q := A(c, b); art_bush(c, q.x, q.y, false)
	case "miller_house":
		p := A(c, a); art_millstone(c, p.x, p.y)
		q := A(c, b); art_sacks(c, q.x, q.y)
	case "stonecollector_tent":
		p := A(c, a); art_rocks(c, p.x, p.y, 14)
		q := A(c, b); art_pick(c, q.x, q.y)
	case "miner_house":
		r := A(c, k); art_mine_mouth(c, r.x, r.y)
		p := A(c, a); art_cart(c, p.x, p.y + 6, .Stone)
		q := A(c, b); art_pick(c, q.x, q.y)
	case "gold_miner_house":
		p := A(c, a); art_nuggets(c, p.x, p.y)
		q := A(c, b); art_cart(c, q.x, q.y, .Yellow)
	case "clayworker_tent":
		p := A(c, a); art_clay_pit(c, p.x - 10, p.y)
		q := A(c, b); art_pot(c, q.x, q.y, 6)
	case "potter_house":
		r := A(c, k); art_kiln(c, r.x, r.y)
		p := A(c, a); art_shelf_pots(c, p.x, p.y + 4)
	case "baker_house":
		r := A(c, k); art_oven(c, r.x, r.y)
		p := A(c, a); art_loaves(c, p.x, p.y + 4)
		q := A(c, b); art_sacks(c, q.x, q.y)
	case "brewery_house":
		p := A(c, a); art_vat(c, p.x, p.y)
		q := A(c, b); art_barrels(c, q.x + 6, q.y)
	case "tailor_house":
		p := A(c, a); art_cloth(c, p.x, p.y)
		q := A(c, b); art_rack(c, q.x, q.y, 22, 26)
		art_quad(c, {q.x - 8, 6, q.y + 0.5}, {16, 0, 0}, {0, 19, 0}, .Turquoise)
	case "webmill_house":
		p := A(c, a); art_loom(c, p.x, p.y)
		q := A(c, b); art_sacks(c, q.x, q.y)
	case "toolsmith_house":
		p := A(c, a); art_anvil(c, p.x, p.y)
		q := A(c, b); art_tool_rack(c, q.x, q.y)
	case "iron_smelter_house":
		p := A(c, a); art_furnace(c, p.x, p.y - 4)
		q := A(c, b); art_rocks(c, q.x, q.y, 10, .Black)
	case "goldsmithery_house":
		p := A(c, a); art_forge(c, p.x, p.y)
		q := A(c, b); art_nuggets(c, q.x, q.y)
	case "weaponsmithery_swords_house":
		p := A(c, a); art_swords(c, p.x, p.y)
		q := A(c, b); art_anvil(c, q.x, q.y)
	case "weapon_smithery_armory":
		p := A(c, a); art_shields(c, p.x, p.y)
		q := A(c, b); art_anvil(c, q.x, q.y)
	case "stock_tent", "stock_house":
		p := A(c, a); art_crates(c, p.x, p.y)
		q := A(c, b); art_barrels(c, q.x + 6, q.y)
		if viking == "stock_house" { r := A(c, k); art_sacks(c, r.x, r.y + 10) }
	case "merchant_house":
		p := A(c, a); art_stall(c, p.x, p.y)
		q := A(c, b); art_crates(c, q.x + 4, q.y)
	case "barracks_house":
		p := A(c, a); art_spears(c, p.x, p.y)
		q := A(c, b); art_shields(c, q.x + 4, q.y)
	case "tower_house":
		p := A(c, a); art_spears(c, p.x, p.y)
	}
}

// ---------------------------------------------------------------- buildings

// The lot's centre and half extents, kept a little inside its edge.
art_lot_frame :: proc(lot: Art_Lot) -> (cx, cz, hx, hz: f32) {
	return (lot.x0 + lot.x1) / 2, (lot.z0 + lot.z1) / 2, (lot.x1 - lot.x0) / 2 - 6, (lot.z1 - lot.z0) / 2 - 8
}

// art_igloo: a snow-block dome with a low entrance tunnel towards the door
// and a skirt of snow round its foot.
art_igloo :: proc(c: ^Art_Canvas, x, z, rx0, rz0, h0, door_x, door_z: f32, m: Art_Material = .Ice) {
	rx, rz, h := rx0 * 1.15, rz0 * 1.15, h0 * 1.15
	art_dome(c, x, z, rx + 5, rz + 8, 5, .Snow)
	art_dome(c, x, z, rx, rz, h, m)
	// A hide laid over the crown, held by poles leaning on the back.
	art_dome(c, x + rx * 0.08, z - rz * 0.05, rx + 0.8, rz + 0.8, h + 0.8, .Hide, 0, 1.0)
	art_tube(c, {x - rx * 0.75, 0, z - rz * 0.2}, {x - rx * 0.6, h * 1.05, z - rz * 0.35}, 1.4, .Wood)
	art_tube(c, {x - rx * 0.62, 0, z - rz * 0.1}, {x - rx * 0.66, h * 0.95, z - rz * 0.3}, 1.2, .Wood)
	// The tunnel runs from the dome's front to the door.
	tx := x + (door_x - x) * 0.55
	tz := min(z + rz * 0.85, door_z - 6)
	art_dome(c, tx, tz, 15, 18, 19, m)
	art_door(c, tx, tz + 18, 15, 14)
}

// art_log_pile: logs stacked along x, `rows` high, the bottom row `count` long.
art_log_pile :: proc(c: ^Art_Canvas, x, z: f32, count, rows: int, length: f32 = 30, r: f32 = 4) {
	for row in 0 ..< rows {
		n := count - row
		for k in 0 ..< n {
			lx := x + (f32(k) - f32(n - 1) / 2) * (2 * r + 0.5)
			ly := r + f32(row) * (2 * r - 1)
			art_tube(c, {lx, ly, z - length / 2}, {lx, ly, z + length / 2}, r, .Bark, .Log_End)
		}
	}
}

// art_stump_axe: a chopping block with an axe in it.
art_stump_axe :: proc(c: ^Art_Canvas, x, z: f32) {
	art_cylinder(c, x, z, 7, 8, 0, 9, .Bark, .Log_End)
	art_tube(c, {x - 1, 9, z}, {x - 13, 21, z + 4}, 1.3, .Wood_Light)
	art_quad(c, {x - 4, 6, z - 1}, {6, 0, 0}, {0, 7, 0}, .Metal)
}

// art_rocks: a heap of stones round (x, z).
art_rocks :: proc(c: ^Art_Canvas, x, z, size: f32, m: Art_Material = .Stone) {
	OFFSETS := [7][3]f32{{0, 0, 0}, {-9, 0, 4}, {9, 0, 3}, {-4, 0, 12}, {6, 0, 12}, {-2, 7, 4}, {4, 6, 6}}
	for o, k in OFFSETS {
		r := size * (k < 5 ? 0.55 : 0.45)
		art_dome(c, x + o.x * size / 10, z + o.z * size / 10, r, r * 1.2, r * 0.9, m, o.y * size / 10, -0.5, math.PI / 2)
	}
}

// art_pick: a pick leaning on something at (x, z).
art_pick :: proc(c: ^Art_Canvas, x, z: f32) {
	art_tube(c, {x, 0, z}, {x + 4, 20, z - 2}, 1.2, .Wood_Light)
	art_tube(c, {x - 3, 20, z - 2}, {x + 11, 18, z - 2}, 1.4, .Metal)
}

// art_pot: a round clay pot.
art_pot :: proc(c: ^Art_Canvas, x, z, r: f32, m: Art_Material = .Clay) {
	art_dome(c, x, z, r, r, r, m, r * 0.9, -math.PI / 2, math.PI / 2)
	art_disc(c, x, z, r * 0.45, r * 0.45, r * 1.85, .Hole)
}

// art_banner: a pole with a cloth of two colours.
art_banner :: proc(c: ^Art_Canvas, x, z, h: f32, a, b: Art_Material) {
	art_tube(c, {x, 0, z}, {x, h, z}, 1.5, .Wood)
	art_quad(c, {x + 1.5, h - 4, z}, {16, -2, 0}, {0, -9, 0}, a)
	art_quad(c, {x + 1.5, h - 13, z}, {16, -2, 0}, {0, -8, 0}, b)
}

// art_bucket_frame: two posts and a crossbar with a bucket on a rope above
// (x, z), `height` high.
art_bucket_frame :: proc(c: ^Art_Canvas, x, z, span, height: f32, post: Art_Material = .Wood) {
	art_tube(c, {x - span, 0, z}, {x - span, height, z}, 2.2, post)
	art_tube(c, {x + span, 0, z}, {x + span, height, z}, 2.2, post)
	art_tube(c, {x - span - 3, height, z}, {x + span + 3, height, z}, 2, .Wood_Light, .Log_End)
	art_tube(c, {x, height, z}, {x, height - 14, z}, 0.6, .Rope)
	art_cylinder(c, x, z, 4, 4, height - 22, 8, .Wood_Light, .Water)
}

art_inuit :: proc(c: ^Art_Canvas, role: Tribe_House_Role, lot: Art_Lot) {
	cx, cz, hx, hz := art_lot_frame(lot)
	dx, dz := lot.door_x, lot.door_z
	#partial switch role {
	case .Well:
		// A hole in the ice, rimmed with blocks, under a frame with a bucket.
		wx, wz := cx, cz
		art_dome(c, wx, wz, 34, 40, 5, .Snow)
		art_cylinder(c, wx, wz, 22, 26, 0, 12, .Ice)
		art_disc(c, wx, wz, 22, 26, 12, .Snow, 0.72)
		art_disc(c, wx, wz, 16, 19, 8, .Water)
		art_bucket_frame(c, wx, wz, 26, 40, .Bone)
		art_igloo(c, cx - hx * 0.65, cz - hz * 0.55, 16, 18, 20, cx - hx * 0.4, cz - hz * 0.2)
	case .School:
		// Two joined igloos, a carved pole with a banner and bone arches.
		art_igloo(c, cx - hx * 0.15, cz - hz * 0.25, hx * 0.62, hz * 0.58, 50, dx, dz)
		art_igloo(c, cx + hx * 0.55, cz - hz * 0.45, hx * 0.35, hz * 0.35, 30, cx + hx * 0.7, cz)
		art_banner(c, cx - hx * 0.75, cz + hz * 0.45, 64, .Red, .Turquoise)
		// A whale-rib arch.
		ax, az := cx + hx * 0.5, cz + hz * 0.6
		art_tube(c, {ax - 12, 0, az}, {ax - 6, 20, az}, 2, .Bone)
		art_tube(c, {ax - 6, 20, az}, {ax, 26, az}, 1.8, .Bone)
		art_tube(c, {ax + 12, 0, az}, {ax + 6, 20, az}, 2, .Bone)
		art_tube(c, {ax + 6, 20, az}, {ax, 26, az}, 1.8, .Bone)
	case .Barracks:
		// A great hall of three joined domes between two round ice towers,
		// with a spear rack and a banner.
		hz2 := cz - hz * 0.2
		art_dome(c, cx, hz2, hx * 0.95, hz * 0.6, 5, .Snow)
		for side in ([2]f32{-1, 1}) {
			art_dome(c, cx + side * hx * 0.42, hz2 - 4, hx * 0.32, hz * 0.36, 40, .Ice)
		}
		art_dome(c, cx, hz2, hx * 0.42, hz * 0.45, 58, .Ice)
		art_dome(c, cx, hz2, hx * 0.42 + 0.8, hz * 0.45 + 0.8, 58.8, .Hide, 0, 1.15)
		for side in ([2]f32{-1, 1}) {
			tx := cx + side * hx * 0.8
			art_cylinder(c, tx, hz2 + hz * 0.15, 12, 14, 0, 56, .Ice)
			art_cylinder(c, tx, hz2 + hz * 0.15, 13, 15, 56, 4, .Ice)
			art_cone(c, tx, hz2 + hz * 0.15, 14, 16, 60, 16, .Snow)
		}
		art_dome(c, cx, hz2 + hz * 0.4, 17, 20, 26, .Ice)
		art_door(c, cx, hz2 + hz * 0.4 + 20, 18, 20)
		for k in 0 ..< 5 {
			sx := cx - hx * 0.45 + f32(k) * 5
			art_tube(c, {sx, 0, cz + hz * 0.6}, {sx + 3, 34, cz + hz * 0.45}, 0.9, .Wood_Light)
			art_cone(c, sx + 3, cz + hz * 0.45, 1.6, 1.6, 34, 6, .Metal)
		}
		art_banner(c, cx + hx * 0.4, cz + hz * 0.55, 66, .Turquoise, .White)
	}
}

art_maya :: proc(c: ^Art_Canvas, role: Tribe_House_Role, lot: Art_Lot) {
	cx, cz, hx, hz := art_lot_frame(lot)
	dx, dz := lot.door_x, lot.door_z
	#partial switch role {
	case .Well:
		// A stone well on two steps, with a painted frame and a bucket.
		art_frustum(c, cx - hx * 0.8, cz - hz * 0.7, cx + hx * 0.8, cz + hz * 0.7, 0, 5, 2, .Sandstone, .Sandstone)
		art_frustum(c, cx - hx * 0.6, cz - hz * 0.5, cx + hx * 0.6, cz + hz * 0.5, 5, 5, 2, .Sandstone, .Plaster)
		art_cylinder(c, cx, cz, 18, 22, 10, 12, .Sandstone)
		art_disc(c, cx, cz, 18, 22, 22, .Sandstone, 0.74)
		art_disc(c, cx, cz, 13, 16, 18, .Water)
		art_bucket_frame(c, cx, cz, 22, 50, .Turquoise)
		art_box(c, cx - 26, 46, cz - 2, cx + 26, 49, cz + 2, .Red)
	case .School:
		// A stepped platform with stairs and a small plastered house on top.
		x0, x1 := cx - hx * 0.85, cx + hx * 0.85
		z0, z1 := cz - hz * 0.8, cz + hz * 0.55
		for tier in 0 ..< 3 {
			inset := f32(tier) * 13
			art_frustum(c, x0 + inset, z0 + inset, x1 - inset, z1 - inset, f32(tier) * 15, 15, 3, .Sandstone, .Sandstone)
		}
		sx := clamp(dx, x0 + 16, x1 - 16)
		for step in 0 ..< 9 {
			y := f32(step) * 5
			art_box(c, sx - 9, y, z1 - f32(step) * 4.3 - 2, sx + 9, y + 5, z1 - f32(step) * 4.3 + 4, .Plaster)
		}
		hx0, hx1 := x0 + 42, x1 - 42
		hz0, hz1 := z0 + 40, z1 - 40
		art_box(c, hx0, 45, hz0, hx1, 70, hz1, .Plaster)
		art_box(c, hx0, 62, hz1, hx1, 66, hz1 + 0.5, .Red)
		art_door(c, sx, hz1 + 0.6, 10, 15)
		// The door sits on the platform's top, raised with it.
		art_quad(c, {sx - 5, 45, hz1 + 0.7}, {10, 0, 0}, {0, 14, 0}, .Hole)
		art_hip_roof(c, hx0 - 6, hz0 - 6, hx1 + 6, hz1 + 6, 70, 26)
		art_banner(c, x0 + 8, z1 - 6, 58, .Turquoise, .Red)
		art_dome(c, x1 - 6, z1 - 2, 9, 9, 14, .Leaf, 0, -0.3)
	}
}

art_natives :: proc(c: ^Art_Canvas, role: Tribe_House_Role, lot: Art_Lot) {
	cx, cz, hx, hz := art_lot_frame(lot)
	dx, dz := lot.door_x, lot.door_z
	tipi :: art_tipi
	#partial switch role {
	case .Well:
		// A ring of logs round the water under a frame with a bucket.
		art_cylinder(c, cx, cz, 20, 24, 0, 13, .Bark)
		for k in 0 ..< 3 {
			art_cylinder(c, cx, cz, 20.6, 24.6, f32(k) * 4.4 + 3.6, 0.8, .Wood)
		}
		art_disc(c, cx, cz, 20, 24, 13, .Log_End, 0.8)
		art_disc(c, cx, cz, 15, 18, 9, .Water)
		art_bucket_frame(c, cx, cz, 26, 42)
		art_pot(c, cx + hx * 0.7, cz + hz * 0.55, 5)
	case .School:
		// A great painted tipi beside a totem pole with spread wings.
		tipi(c, cx - hx * 0.2, cz - hz * 0.3, hx * 0.5, 78, .Turquoise, dx, dz)
		art_cone(c, cx - hx * 0.2, cz - hz * 0.3, hx * 0.5 + 0.7, hx * 0.6 + 0.7, 0, 78, .Red, 0.36, 0.42)
		tx, tz := cx + hx * 0.65, cz + hz * 0.3
		COLOURS := [4]Art_Material{.Red, .Wood_Light, .Turquoise, .Yellow}
		for k in 0 ..< 4 {
			art_cylinder(c, tx, tz, 5, 5, f32(k) * 15, 15, COLOURS[k])
			art_cylinder(c, tx, tz, 5.4, 5.4, f32(k) * 15 + 6, 3, .Black)
		}
		art_quad(c, {tx - 5, 52, tz + 2}, {-14, 6, 0}, {0, 6, 0}, .Turquoise)
		art_quad(c, {tx + 5, 52, tz + 2}, {14, 6, 0}, {0, 6, 0}, .Turquoise)
		art_cone(c, tx, tz, 6, 6, 60, 8, .Yellow)
		art_disc(c, cx - hx * 0.65, cz + hz * 0.65, 9, 10, 0.5, .Stone)
		art_dome(c, cx - hx * 0.65, cz + hz * 0.65, 5, 5, 6, .Fire, 0.5)
	}
}

// ---------------------------------------------------------------- viewer

// A painted picture: the texture entry it is drawn with (an index into
// Map_View.textures) and its pixels, kept for picking.
House_Art :: struct {
	key:     int,
	texture: int,
	image:   rl.Image,
}

// house_art_entry: the texture our picture of a house type is drawn with,
// painted on first use; false for a type drawn with its donor's sprite.
house_art_entry :: proc(view: ^Map_View, house: int) -> (art: ^House_Art, ok: bool) {
	if !view.has_house_set || house < 0 || house >= len(view.house_set.houses) { return nil, false }
	if cached, found := view.house_art_of[house]; found {
		if cached < 0 { return nil, false }
		return &view.house_art[cached], true
	}
	view.house_art_of[house] = -1
	tribe, role, viking, has_role := house_art_role(&view.house_set, house)
	if !has_role || !house_art_painted(&view.house_set, house) { return nil, false }
	key := house_art_key(tribe, viking)
	for &a, i in view.house_art {
		if a.key == key {
			view.house_art_of[house] = i
			return &a, true
		}
	}
	definition := &view.house_set.houses[house]
	element, found := find_landscape(&view.landscape, definition.temp_landscape)
	if !found || !definition.has_temp_landscape { return nil, false }
	runs := landscape_area(&view.landscape, view.landscape.elements[element].base_area)
	lot := house_art_lot(runs, definition.entry_x, definition.entry_y)
	image, hotspot, painted := paint_house_art(tribe, role, viking, lot)
	if !painted { return nil, false }
	texture := rl.LoadTextureFromImage(image)
	append(&view.textures, Map_Texture{element = -1, frame = key, texture = texture, hotspot = hotspot, width = int(image.width), height = int(image.height)})
	append(&view.house_art, House_Art{key = key, texture = len(view.textures) - 1, image = image})
	view.house_art_of[house] = len(view.house_art) - 1
	return &view.house_art[len(view.house_art) - 1], true
}

// house_art_covers: the picture has a solid pixel at (x, y) of its image.
house_art_covers :: proc(art: ^House_Art, x, y: int) -> bool {
	if x < 0 || y < 0 || x >= int(art.image.width) || y >= int(art.image.height) { return false }
	pixels := ([^]rl.Color)(art.image.data)
	return pixels[y * int(art.image.width) + x].a >= 200
}

destroy_house_art :: proc(view: ^Map_View) {
	for &a in view.house_art { rl.UnloadImage(a.image) }
	delete(view.house_art)
	delete(view.house_art_of)
}
