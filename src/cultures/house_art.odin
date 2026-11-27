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
}

// The ground a building stands on, from its type's base area: the cells'
// extent and the door (its entry cell), in scene units round the anchor (x
// right, z towards the viewer).
Art_Lot :: struct {
	x0, x1, z0, z1: f32,
	door_x, door_z: f32,
}

// The tribes and roles painted here: every role whose donor is the tribe's
// building for another role.
HOUSE_ART_ROLES :: [?]struct {
	tribe: int,
	role:  Tribe_House_Role,
}{
	{2, .Craft}, {2, .Well}, {2, .School},
	{3, .Wood}, {3, .Field}, {3, .Mine}, {3, .Craft}, {3, .Metal}, {3, .Well}, {3, .School}, {3, .Barracks},
	{4, .Mine}, {4, .Craft}, {4, .Metal}, {4, .Well}, {4, .School},
}

// house_art_painted: a picture of ours stands for the tribe's variant of the
// role.
house_art_painted :: proc(tribe: int, role: Tribe_House_Role) -> bool {
	for entry in HOUSE_ART_ROLES { if entry.tribe == tribe && entry.role == role { return true } }
	return false
}

// house_art_role: the tribe and Viking role a house type is the variant of;
// false for any other type.
house_art_role :: proc(set: ^House_Set, house: int) -> (tribe: int, role: Tribe_House_Role, ok: bool) {
	if set == nil { return }
	for entry in set.tribe_houses {
		if entry.house != house { continue }
		for r in VIKING_HOUSE_ROLES {
			if entry_name_equal(r.house, entry.viking) { return entry.tribe, r.role, true }
		}
	}
	return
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
art_splat :: proc(c: ^Art_Canvas, p, n: [3]f32, m: Art_Material, a, b: f32, shadows := true) {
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

// paint_house_art paints the tribe's building for the role on its lot.
paint_house_art :: proc(tribe: int, role: Tribe_House_Role, lot: Art_Lot) -> (image: rl.Image, hotspot: Terrain_Point, ok: bool) {
	if !house_art_painted(tribe, role) { return }
	c := art_canvas_make(u32(tribe * 64 + int(role)) * 2654435761 + 12345, context.temp_allocator)
	switch tribe {
	case 2: art_maya(&c, role, lot)
	case 3: art_inuit(&c, role, lot)
	case 4: art_natives(&c, role, lot)
	}
	return art_finish(&c)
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
	case .Wood:
		// An igloo with a pile of logs and a chopping block before it.
		art_igloo(c, cx - hx * 0.2, cz - hz * 0.25, hx * 0.55, hz * 0.55, 40, dx, dz)
		art_log_pile(c, cx + hx * 0.55, cz + hz * 0.25, 4, 3)
		art_stump_axe(c, cx - hx * 0.7, cz + hz * 0.55)
	case .Field:
		// An igloo with a drying rack of bundles and sacks.
		art_igloo(c, cx - hx * 0.15, cz - hz * 0.3, hx * 0.55, hz * 0.5, 38, dx, dz)
		rx, rz := cx + hx * 0.55, cz + hz * 0.2
		art_tube(c, {rx - 16, 0, rz}, {rx - 16, 30, rz}, 1.6, .Wood)
		art_tube(c, {rx + 16, 0, rz}, {rx + 16, 30, rz}, 1.6, .Wood)
		art_tube(c, {rx - 19, 30, rz}, {rx + 19, 30, rz}, 1.4, .Wood_Light)
		for k in 0 ..< 5 {
			bx := rx - 12 + f32(k) * 6
			art_cone(c, bx, rz, 3, 3, 30, -14, .Grain)
		}
		art_dome(c, cx - hx * 0.7, cz + hz * 0.6, 7, 8, 12, .Hide_Light, 0, -0.4)
		art_dome(c, cx - hx * 0.45, cz + hz * 0.7, 6, 7, 10, .Hide_Light, 0, -0.4)
	case .Mine:
		// An igloo, a heap of stone and a sledge with a pick.
		art_igloo(c, cx - hx * 0.25, cz - hz * 0.3, hx * 0.5, hz * 0.5, 36, dx, dz)
		art_rocks(c, cx + hx * 0.55, cz - hz * 0.05, 14)
		sx, sz := cx + hx * 0.35, cz + hz * 0.6
		art_tube(c, {sx - 18, 2, sz - 5}, {sx + 14, 2, sz - 5}, 1.5, .Bone)
		art_tube(c, {sx - 18, 2, sz + 5}, {sx + 14, 2, sz + 5}, 1.5, .Bone)
		art_box(c, sx - 14, 3, sz - 6, sx + 10, 7, sz + 6, .Wood_Light)
		art_rocks(c, sx - 2, sz - 2, 6)
		art_pick(c, cx - hx * 0.75, cz + hz * 0.45)
	case .Craft:
		// An igloo with a hide tent beside it, pots and a work bench.
		art_igloo(c, cx - hx * 0.25, cz - hz * 0.3, hx * 0.5, hz * 0.5, 36, dx, dz)
		art_cone(c, cx + hx * 0.5, cz - hz * 0.2, 20, 26, 0, 46, .Hide_Light)
		art_cone(c, cx + hx * 0.5, cz - hz * 0.2, 20.6, 26.6, 0, 46, .Hide, 0.55, 0.62)
		art_tube(c, {cx + hx * 0.5 - 3, 40, cz - hz * 0.2}, {cx + hx * 0.5 - 6, 54, cz - hz * 0.2}, 1, .Wood)
		art_tube(c, {cx + hx * 0.5 + 3, 40, cz - hz * 0.2}, {cx + hx * 0.5 + 6, 54, cz - hz * 0.2}, 1, .Wood)
		art_box(c, cx + hx * 0.1, 0, cz + hz * 0.45, cx + hx * 0.6, 9, cz + hz * 0.7, .Wood, .Wood_Light)
		art_pot(c, cx + hx * 0.25, cz + hz * 0.57, 4, .Clay)
		art_pot(c, cx - hx * 0.7, cz + hz * 0.55, 6, .Clay)
		art_pot(c, cx - hx * 0.55, cz + hz * 0.75, 5, .Bone)
	case .Metal:
		// A stone igloo with a smoking forge chimney and an anvil.
		art_igloo(c, cx - hx * 0.15, cz - hz * 0.3, hx * 0.55, hz * 0.52, 40, dx, dz, .Stone)
		art_cylinder(c, cx + hx * 0.15, cz - hz * 0.55, 7, 8, 26, 26, .Stone)
		art_disc(c, cx + hx * 0.15, cz - hz * 0.55, 5, 6, 52.5, .Fire)
		fx, fz := cx + hx * 0.6, cz + hz * 0.3
		art_box(c, fx - 12, 0, fz - 10, fx + 12, 12, fz + 8, .Stone)
		art_quad(c, {fx - 7, 2, fz + 8.5}, {14, 0, 0}, {0, 8, 0}, .Fire)
		art_cylinder(c, cx - hx * 0.65, cz + hz * 0.6, 6, 7, 0, 8, .Bark, .Log_End)
		art_box(c, cx - hx * 0.65 - 8, 8, cz + hz * 0.6 - 4, cx - hx * 0.65 + 8, 14, cz + hz * 0.6 + 4, .Metal)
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
	case .Craft:
		// A sandstone workshop with a hip roof of thatch, a kiln and pots.
		bx0, bx1 := cx - hx * 0.75, cx + hx * 0.3
		bz0, bz1 := cz - hz * 0.6, cz + hz * 0.25
		art_frustum(c, bx0, bz0, bx1, bz1, 0, 34, 4, .Sandstone)
		art_box(c, bx0 + 3, 26, bz1 - 3.5, bx1 - 3, 30, bz1 - 3, .Red)
		art_hip_roof(c, bx0 - 6, bz0 - 6, bx1 + 6, bz1 + 6, 34, 32)
		art_door(c, clamp(dx, bx0 + 12, bx1 - 12), bz1 - 4, 14, 22)
		kx, kz := cx + hx * 0.6, cz - hz * 0.15
		art_dome(c, kx, kz, 15, 17, 24, .Clay)
		art_door(c, kx, kz + 16, 8, 9)
		art_cylinder(c, kx + 3, kz - 6, 3, 3, 18, 12, .Clay)
		art_pot(c, cx + hx * 0.45, cz + hz * 0.6, 6, .Clay)
		art_pot(c, cx + hx * 0.7, cz + hz * 0.55, 5, .Turquoise)
		art_pot(c, cx - hx * 0.55, cz + hz * 0.6, 5, .Red)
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
	tipi :: proc(c: ^Art_Canvas, x, z, r, h: f32, band: Art_Material, door_x, door_z: f32) {
		art_cone(c, x, z, r, r * 1.2, 0, h, .Hide_Light)
		art_cone(c, x, z, r + 0.6, r * 1.2 + 0.6, 0, h, band, 0.18, 0.26)
		art_cone(c, x, z, r + 0.6, r * 1.2 + 0.6, 0, h, .Black, 0.55, 0.58)
		for k in 0 ..< 5 {
			theta := f32(k) * 1.26 + 0.4
			art_tube(c, {x + math.cos(theta) * 2, h - 4, z + math.sin(theta) * 2}, {x + math.cos(theta) * 7, h + 12, z + math.sin(theta) * 7}, 1, .Wood)
		}
		// The door faces the entry.
		fz := z + r * 1.2 * 0.92
		fx := x + clamp(door_x - x, -r * 0.3, r * 0.3)
		art_quad(c, {fx - 6, 0.5, fz + 1}, {12, 0, 0}, {6, h * 0.32, -r * 0.35}, .Hole, true)
		_ = door_z
	}
	#partial switch role {
	case .Mine:
		tipi(c, cx - hx * 0.25, cz - hz * 0.3, hx * 0.42, 62, .Red, dx, dz)
		art_rocks(c, cx + hx * 0.55, cz - hz * 0.05, 14)
		art_pick(c, cx + hx * 0.2, cz + hz * 0.55)
		art_cylinder(c, cx - hx * 0.65, cz + hz * 0.55, 7, 8, 0, 10, .Thatch)
		art_rocks(c, cx - hx * 0.65, cz + hz * 0.52, 4)
	case .Craft:
		// A long lodge of reed mats with a loom and pots.
		lodge_x, lodge_z := cx - hx * 0.15, cz - hz * 0.25
		art_dome(c, lodge_x, lodge_z, hx * 0.62, hz * 0.42, 44, .Reed)
		art_dome(c, lodge_x, lodge_z, hx * 0.62 + 0.8, hz * 0.42 + 0.8, 44.8, .Bark, 0, 1.2)
		art_tube(c, {lodge_x - 4, 42, lodge_z}, {lodge_x - 8, 56, lodge_z}, 1, .Wood)
		art_tube(c, {lodge_x + 4, 42, lodge_z}, {lodge_x + 9, 55, lodge_z}, 1, .Wood)
		art_door(c, clamp(dx, lodge_x - hx * 0.3, lodge_x + hx * 0.3), lodge_z + hz * 0.42, 14, 22)
		lx, lz := cx + hx * 0.65, cz + hz * 0.2
		art_tube(c, {lx - 10, 0, lz}, {lx - 10, 32, lz}, 1.4, .Wood)
		art_tube(c, {lx + 10, 0, lz}, {lx + 10, 32, lz}, 1.4, .Wood)
		art_tube(c, {lx - 12, 32, lz}, {lx + 12, 32, lz}, 1.2, .Wood)
		art_quad(c, {lx - 9, 8, lz + 0.5}, {18, 0, 0}, {0, 8, 0}, .Red)
		art_quad(c, {lx - 9, 16, lz + 0.5}, {18, 0, 0}, {0, 7, 0}, .White)
		art_quad(c, {lx - 9, 23, lz + 0.5}, {18, 0, 0}, {0, 7, 0}, .Turquoise)
		art_pot(c, cx - hx * 0.6, cz + hz * 0.6, 6)
		art_pot(c, cx - hx * 0.35, cz + hz * 0.68, 5)
	case .Metal:
		// A tipi with a stone forge, fire and an anvil stone.
		tipi(c, cx - hx * 0.3, cz - hz * 0.35, hx * 0.38, 56, .Yellow, dx, dz)
		fx, fz := cx + hx * 0.5, cz - hz * 0.05
		art_box(c, fx - 13, 0, fz - 11, fx + 13, 14, fz + 9, .Stone)
		art_cylinder(c, fx + 5, fz - 6, 5, 5, 14, 18, .Stone)
		art_quad(c, {fx - 8, 2, fz + 9.5}, {14, 0, 0}, {0, 9, 0}, .Fire)
		art_dome(c, cx - hx * 0.3, cz + hz * 0.6, 9, 10, 9, .Stone, 0, -0.3)
		art_box(c, cx - hx * 0.3 - 7, 8, cz + hz * 0.6 - 3, cx - hx * 0.3 + 7, 12, cz + hz * 0.6 + 3, .Metal)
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
	tribe, role, has_role := house_art_role(&view.house_set, house)
	if !has_role || !house_art_painted(tribe, role) { return nil, false }
	key := tribe * 64 + int(role)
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
	image, hotspot, painted := paint_house_art(tribe, role, lot)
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
