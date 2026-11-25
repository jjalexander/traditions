package cultures

import "core:testing"
import rl "vendor:raylib"

@(test)
house_window_kind_follows_the_state_flags :: proc(t: ^testing.T) {
	// State values of installed houses.cif types.
	testing.expect_value(t, house_window_kind(2 | 4 | 8 | 128, true), House_Window_Kind.Storage) // stock_house
	testing.expect_value(t, house_window_kind(2 | 4 | 8 | 128, false), House_Window_Kind.Foreign_Storage)
	testing.expect_value(t, house_window_kind(2 | 4 | 32, true), House_Window_Kind.School)
	testing.expect_value(t, house_window_kind(2 | 4 | 32, false), House_Window_Kind.School)
	testing.expect_value(t, house_window_kind(2 | 4 | 64, true), House_Window_Kind.Barracks)
	testing.expect_value(t, house_window_kind(1 | 4, true), House_Window_Kind.Dwelling) // home_house
	testing.expect_value(t, house_window_kind(1 | 4 | 512 | 1024, false), House_Window_Kind.Dwelling) // maya_home
	testing.expect_value(t, house_window_kind(2 | 4, true), House_Window_Kind.Workshop) // woodworker_tent
	testing.expect_value(t, house_window_kind(2 | 4 | 128, true), House_Window_Kind.Workshop) // tower_house
	testing.expect_value(t, house_window_kind(16 | 4, true), House_Window_Kind.Other) // fountain_tent
}

@(test)
house_window_sits_in_the_bottom_right_corner :: proc(t: ^testing.T) {
	testing.expect_value(t, house_window_origin(.Workshop, 1920, 1080, 1), rl.Vector2{1920 - 212, 1080 - 344})
	testing.expect_value(t, house_window_origin(.Storage, 800, 600, 1), rl.Vector2{500, 150})
	testing.expect_value(t, house_window_origin(.Foreign_Storage, 1920, 1080, 1), rl.Vector2{1920 - 192, 1080 - 370})
	testing.expect_value(t, house_window_origin(.School, 3840, 2160, 2), rl.Vector2{3840 - 600, 2160 - 900})
}

@(test)
house_window_buttons_keep_the_original_slots :: proc(t: ^testing.T) {
	list := house_window_buttons(.Dwelling, true, 1 | 4)
	testing.expect_value(t, list.count, 2)
	testing.expect_value(t, list.buttons[0].id, House_Button.Close)
	testing.expect_value(t, [4]int{list.buttons[0].x, list.buttons[0].y, list.buttons[0].w, list.buttons[0].h}, [4]int{183, 10, 19, 19})
	// Jump to house leads the bar of an undefended house (0x44c910).
	jump := list.buttons[1]
	testing.expect_value(t, jump.id, House_Button.Jump_To_House)
	testing.expect_value(t, [4]int{jump.x, jump.y, jump.w, jump.h}, [4]int{15, 344 - 30, 20, 20})
	// Toggle defence mode comes first on the player's own defended house...
	storage := house_window_buttons(.Storage, true, 2 | 4 | 8 | 128)
	testing.expect_value(t, storage.buttons[0].x, 300 - 29)
	testing.expect_value(t, [2]int{storage.buttons[1].x, storage.buttons[1].y}, [2]int{35, 450 - 30})
	// ...and another player's house has the jump alone.
	others := house_window_buttons(.Foreign_Storage, false, 2 | 4 | 8 | 128)
	testing.expect_value(t, [2]int{others.buttons[1].x, others.buttons[1].y}, [2]int{15, 370 - 30})
}

@(test)
house_people_spread_over_the_box :: proc(t: ^testing.T) {
	// Five figures in a dwelling's 156-pixel box, as in the original's capture.
	expected := [5]int{20, 49, 78, 107, 136}
	for x, i in expected { testing.expect_value(t, house_person_x(i, 5, 156), x) }
	testing.expect_value(t, house_person_x(0, 1, 156), 20)
	// At most 30 apart.
	testing.expect_value(t, house_person_x(1, 2, 156), 50)
	testing.expect_value(t, house_person_x(3, 4, 220), 110)
	// Many figures crowd together: (220 - 40) / 9 = 20.
	testing.expect_value(t, house_person_x(9, 10, 220), 200)
}

@(test)
house_people_rank_workers_carriers_pupils_then_visitors :: proc(t: ^testing.T) {
	settlers := []Job_Settler{
		{workplace = 2, slot = .Visitor, place = 0},
		{workplace = 2, slot = .Carrier, place = 3},
		{workplace = 1, slot = .Worker, place = 0},
		{workplace = 2, slot = .Worker, place = 2},
		{workplace = 2, slot = .Student, place = 1},
		{workplace = 2, slot = .Worker, place = 0},
		{workplace = -1},
	}
	list := make([dynamic]int)
	defer delete(list)
	house_people(settlers, 2, &list)
	testing.expect_value(t, len(list), 5)
	order := [5]int{5, 3, 1, 4, 0}
	for settler, i in order { testing.expect_value(t, list[i], settler) }
	house_people(settlers, -1, &list)
	testing.expect_value(t, len(list), 0)
}

@(test)
ingame_list_geometry_of_the_school_list :: proc(t: ^testing.T) {
	list := HOUSE_SCHOOL_LIST
	testing.expect_value(t, ingame_list_visible_rows(list), 14)
	testing.expect_value(t, ingame_list_scroll_rows(list), 4)
	testing.expect_value(t, ingame_list_row_width(list, 14), 162)
	testing.expect_value(t, ingame_list_row_width(list, 15), 142)
	testing.expect_value(t, ingame_list_clamp_first(list, 9, 20), 6)
	testing.expect_value(t, ingame_list_clamp_first(list, 3, 10), 0)
	origin := rl.Vector2{500, 150}
	row, ok := ingame_list_row_at(list, origin, 1, 2, 20, origin + rl.Vector2{120, 151 + 12 * 3 + 5})
	testing.expect(t, ok)
	testing.expect_value(t, row, 5)
	_, past := ingame_list_row_at(list, origin, 1, 0, 3, origin + rl.Vector2{120, 151 + 12 * 3 + 5})
	testing.expect(t, !past)
	up, down := ingame_list_arrows(list)
	testing.expect_value(t, up, [2]int{259, 161})
	testing.expect_value(t, down, [2]int{259, 311})

	// A wheel step over the box scrolls a third of it; an arrow click as well.
	first := 0
	testing.expect(t, ingame_list_scroll(list, &first, 20, origin, 1, Game_Pointer{position = origin + rl.Vector2{150, 200}, wheel = -1}))
	testing.expect_value(t, first, 4)
	testing.expect(t, ingame_list_scroll(list, &first, 20, origin, 1, Game_Pointer{position = origin + rl.Vector2{f32(down[0]), f32(down[1])}, left_pressed = true}))
	testing.expect_value(t, first, 6)
	testing.expect(t, !ingame_list_scroll(list, &first, 10, origin, 1, Game_Pointer{position = origin + rl.Vector2{150, 200}, wheel = 1}))
}

@(test)
school_rows_sort_ignoring_case :: proc(t: ^testing.T) {
	testing.expect(t, text_less_fold("[ Armourer", "[ bowmaker"))
	testing.expect(t, text_less_fold("[ gold digger", "[ Goldsmith"))
	testing.expect(t, !text_less_fold("[ Weaver", "[ weaver"))
	testing.expect(t, text_less_fold("[ Potter", "[ Potters"))
}
