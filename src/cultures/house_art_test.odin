package cultures

import "core:testing"
import rl "vendor:raylib"

@(test)
every_tribe_house_paints_a_picture_round_its_anchor :: proc(t: ^testing.T) {
	lot := Art_Lot{x0 = -96, x1 = 96, z0 = -98, z1 = 126, door_x = 16, door_z = 84}
	for tribe in 2 ..= 4 {
		for r in VIKING_HOUSE_ROLES {
			image, hotspot, ok := paint_house_art(tribe, r.role, r.house, lot)
			testing.expectf(t, ok, "%d %s not painted", tribe, r.house)
			if !ok { continue }
			defer rl.UnloadImage(image)
			// A building-sized picture whose anchor lies inside it.
			testing.expectf(t, image.width >= 60 && image.width <= ART_W && image.height >= 40, "%d %s is %dx%d", tribe, r.house, image.width, image.height)
			testing.expectf(t, hotspot.x < 0 && hotspot.x > -int(image.width) && hotspot.y < 0 && hotspot.y > -int(image.height), "%d %s hotspot %v", tribe, r.house, hotspot)
		}
	}
}

@(test)
houses_of_one_role_get_different_pictures :: proc(t: ^testing.T) {
	// The Inuit woodcutter, joiner and bow maker share a role and a donor;
	// their trades' props tell them apart.
	lot := Art_Lot{x0 = -64, x1 = 96, z0 = -70, z1 = 98, door_x = 48, door_z = 84}
	names := [3]string{"woodworker_tent", "joiner_tent", "weaponsmithery_bows_house"}
	images: [3]rl.Image
	for name, i in names {
		image, _, ok := paint_house_art(3, .Wood, name, lot)
		testing.expect(t, ok)
		images[i] = image
	}
	defer for &image in images { rl.UnloadImage(image) }
	for i in 0 ..< 3 {
		for j in i + 1 ..< 3 {
			a, b := images[i], images[j]
			same := a.width == b.width && a.height == b.height
			if same {
				pa := ([^]rl.Color)(a.data)[:a.width * a.height]
				pb := ([^]rl.Color)(b.data)[:b.width * b.height]
				for k in 0 ..< len(pa) { if pa[k] != pb[k] { same = false; break } }
			}
			testing.expectf(t, !same, "%s and %s look the same", names[i], names[j])
		}
	}
}

@(test)
painting_is_the_same_every_time :: proc(t: ^testing.T) {
	lot := Art_Lot{x0 = -80, x1 = 96, z0 = -70, z1 = 98, door_x = 32, door_z = 112}
	a, _, ok_a := paint_house_art(3, .Barracks, "barracks_house", lot)
	b, _, ok_b := paint_house_art(3, .Barracks, "barracks_house", lot)
	defer { rl.UnloadImage(a); rl.UnloadImage(b) }
	testing.expect(t, ok_a && ok_b)
	testing.expect_value(t, a.width, b.width)
	pa := ([^]rl.Color)(a.data)[:a.width * a.height]
	pb := ([^]rl.Color)(b.data)[:b.width * b.height]
	same := true
	for i in 0 ..< len(pa) { if pa[i] != pb[i] { same = false; break } }
	testing.expect(t, same)
}

@(test)
the_vikings_have_no_pictures_of_ours :: proc(t: ^testing.T) {
	_, _, ok := paint_house_art(0, .Craft, "potter_house", Art_Lot{})
	testing.expect(t, !ok)
}

@(test)
lot_spans_the_base_area_cells :: proc(t: ^testing.T) {
	// One row of three cells round the anchor, and the door two rows down.
	runs := []Area_Run{{row = 0, x = -1, count = 3}}
	lot := house_art_lot(runs, 0, 2)
	testing.expect_value(t, lot.x0, f32(-48))
	testing.expect_value(t, lot.x1, f32(48))
	testing.expect_value(t, lot.door_x, f32(0))
	testing.expect_value(t, lot.door_z, f32(56))
}
