package cultures

import "core:testing"
import rl "vendor:raylib"

@(test)
every_painted_role_gives_a_picture_round_its_anchor :: proc(t: ^testing.T) {
	lot := Art_Lot{x0 = -96, x1 = 96, z0 = -98, z1 = 126, door_x = 16, door_z = 84}
	for entry in HOUSE_ART_ROLES {
		image, hotspot, ok := paint_house_art(entry.tribe, entry.role, lot)
		testing.expectf(t, ok, "%v not painted", entry)
		if !ok { continue }
		defer rl.UnloadImage(image)
		// A building-sized picture whose anchor lies inside it, near its foot.
		testing.expectf(t, image.width >= 60 && image.width <= ART_W && image.height >= 40, "%v is %dx%d", entry, image.width, image.height)
		testing.expectf(t, hotspot.x < 0 && hotspot.x > -int(image.width) && hotspot.y < 0 && hotspot.y > -int(image.height), "%v hotspot %v", entry, hotspot)
		solid := 0
		pixels := ([^]rl.Color)(image.data)[:image.width * image.height]
		for p in pixels { if p.a == 255 { solid += 1 } }
		testing.expectf(t, solid > len(pixels) / 8, "%v has %d solid pixels", entry, solid)
	}
}

@(test)
painting_is_the_same_every_time :: proc(t: ^testing.T) {
	lot := Art_Lot{x0 = -80, x1 = 96, z0 = -70, z1 = 98, door_x = 32, door_z = 112}
	a, _, ok_a := paint_house_art(3, .Barracks, lot)
	b, _, ok_b := paint_house_art(3, .Barracks, lot)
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
roles_with_their_own_building_keep_the_donor :: proc(t: ^testing.T) {
	// The Inuit hunter's igloo and the Maya woodcutter's hut are their own
	// buildings for those roles; the Viking tribe has no variants.
	testing.expect(t, !house_art_painted(3, .Hunt))
	testing.expect(t, !house_art_painted(2, .Wood))
	testing.expect(t, !house_art_painted(0, .Craft))
	testing.expect(t, house_art_painted(3, .Barracks))
	_, _, ok := paint_house_art(3, .Hunt, Art_Lot{})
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
