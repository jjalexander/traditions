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
	testing.expect_value(t, list.count, 3)
	// Burn house two slots after the jump (online help between, left empty).
	testing.expect_value(t, list.buttons[2].id, House_Button.Burn)
	testing.expect_value(t, [2]int{list.buttons[2].x, list.buttons[2].sprite}, [2]int{55, 144})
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
	testing.expect_value(t, others.count, 2)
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

// house_people_session holds the settlers in a session with no book: nobody
// is an adult woman, so every resident lives alone.
@(private = "file")
house_people_session :: proc(settlers: []Job_Settler) -> Job_Session {
	session: Job_Session
	session.settlers = make([dynamic]Job_Settler)
	append(&session.settlers, ..settlers)
	return session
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
	session := house_people_session(settlers)
	defer delete(session.settlers)
	list := make([dynamic]int)
	defer delete(list)
	house_people(&session, 2, &list)
	testing.expect_value(t, len(list), 5)
	order := [5]int{5, 3, 1, 4, 0}
	for settler, i in order { testing.expect_value(t, list[i], settler) }
	house_people(&session, -1, &list)
	testing.expect_value(t, len(list), 0)
}

@(test)
house_people_fill_places_before_visitors_up_to_fifty :: proc(t: ^testing.T) {
	// 55 visitors come before three workers in settler order; the places are
	// filled first (0x4489bc), so the cap of 50 drops visitors only.
	settlers := make([]Job_Settler, 58)
	defer delete(settlers)
	for &settler in settlers[:55] { settler = Job_Settler{workplace = 3, slot = .Visitor, place = JOB_WORKPLACE_PLACES} }
	settlers[55] = Job_Settler{workplace = 3, slot = .Worker, place = 2}
	settlers[56] = Job_Settler{workplace = 3, slot = .Carrier, place = 0}
	settlers[57] = Job_Settler{workplace = 3, slot = .Worker, place = 1}
	session := house_people_session(settlers)
	defer delete(session.settlers)
	list := make([dynamic]int)
	defer delete(list)
	house_people(&session, 3, &list)
	testing.expect_value(t, len(list), HOUSE_PEOPLE_MAX)
	testing.expect_value(t, list[0], 57)
	testing.expect_value(t, list[1], 55)
	testing.expect_value(t, list[2], 56)
	// Then the visitors in their order, the last five left out.
	for i in 3 ..< HOUSE_PEOPLE_MAX { testing.expect_value(t, list[i], i - 3) }
}

@(test)
house_people_list_a_dwellings_residents :: proc(t: ^testing.T) {
	// The residents of dwelling 4 come after its places and before its
	// visitors, wherever they work; the dead and other homes are left out.
	settlers := []Job_Settler{
		{workplace = 4, slot = .Visitor},
		{workplace = 7, slot = .Worker, home = 4, has_home = true},
		{workplace = -1, home = 4, has_home = true},
		{workplace = -1, home = 4, has_home = true, dead = true},
		{workplace = -1, home = 5, has_home = true},
		{workplace = 4, slot = .Worker, place = 0},
	}
	session := house_people_session(settlers)
	defer delete(session.settlers)
	list := make([dynamic]int)
	defer delete(list)
	house_people(&session, 4, &list)
	testing.expect_value(t, len(list), 4)
	order := [4]int{5, 1, 2, 0}
	for settler, i in order { testing.expect_value(t, list[i], settler) }
}

@(test)
house_people_group_a_dwellings_families :: proc(t: ^testing.T) {
	// Dwelling 4: a single man, a couple with their child, a mother with her
	// child, a couple, a single woman, and a child whose mother lives
	// elsewhere. Each family is listed husband, wife, child, the families in
	// the women's order, then those who live alone in settler order.
	MAN, WOMAN, CHILD :: 1, 2, 3
	session: Job_Session
	session.settlers = make([dynamic]Job_Settler)
	session.book.types = make([dynamic]Job_Type)
	session.book.type_by_job = make(map[int]int)
	defer { delete(session.settlers); delete(session.book.types); delete(session.book.type_by_job) }
	for flags, job in ([4]int{0, MASTER_TYPE_HUMAN | MASTER_TYPE_MALE, MASTER_TYPE_HUMAN | MASTER_TYPE_FEMALE, MASTER_TYPE_HUMAN | MASTER_TYPE_CHILD}) {
		if job == 0 { continue }
		session.book.type_by_job[job] = len(session.book.types)
		append(&session.book.types, Job_Type{job = job, flags = flags})
	}
	person :: proc(session: ^Job_Session, job: int, home := 4) -> int {
		entry := Job_Settler{workplace = -1, home = home, has_home = true, partner = -1, child = -1, mother = -1}
		entry.jobs.job = job
		append(&session.settlers, entry)
		return len(session.settlers) - 1
	}
	marry :: proc(session: ^Job_Session, a, b: int) {
		session.settlers[a].partner, session.settlers[a].has_partner = b, true
		session.settlers[b].partner, session.settlers[b].has_partner = a, true
	}
	link :: proc(session: ^Job_Session, mother, child: int) {
		session.settlers[mother].child, session.settlers[mother].has_child = child, true
		session.settlers[child].mother, session.settlers[child].has_mother = mother, true
	}
	single := person(&session, MAN)          // 0
	child_a := person(&session, CHILD)       // 1
	wife_a := person(&session, WOMAN)        // 2
	husband_a := person(&session, MAN)       // 3
	mother_b := person(&session, WOMAN)      // 4
	child_b := person(&session, CHILD)       // 5
	husband_c := person(&session, MAN)       // 6
	wife_c := person(&session, WOMAN)        // 7
	lone_woman := person(&session, WOMAN)    // 8
	away := person(&session, WOMAN, home = 9) // 9
	orphan := person(&session, CHILD)        // 10
	marry(&session, husband_a, wife_a)
	link(&session, wife_a, child_a)
	link(&session, mother_b, child_b)
	marry(&session, husband_c, wife_c)
	link(&session, away, orphan)

	list := make([dynamic]int)
	families := make([dynamic]Family_Group)
	defer { delete(list); delete(families) }
	house_people(&session, 4, &list, &families)
	order := []int{husband_a, wife_a, child_a, mother_b, child_b, husband_c, wife_c, single, lone_woman, orphan}
	testing.expect_value(t, len(list), len(order))
	for settler, i in order { testing.expect_value(t, list[i], settler) }
	testing.expect_value(t, len(families), 3)
	runs := [3]Family_Group{{0, 3}, {3, 2}, {5, 2}}
	for run, i in runs { testing.expect_value(t, families[i], run) }
	// Their homes are numbered in that order, one per family and one per
	// resident living alone; someone of another home has none.
	homes := []int{1, 1, 1, 2, 2, 3, 3, 4, 5, 6}
	for settler, i in order { testing.expect_value(t, house_home_number(&session, 4, settler), homes[i]) }
	testing.expect_value(t, house_home_number(&session, 4, away), 0)
	testing.expect_value(t, house_home_number(&session, 9, single), 0)
}

@(test)
house_people_space_families_apart :: proc(t: ^testing.T) {
	// Two families of two and a single man in a dwelling's 156-pixel box: an
	// empty place between the families and before the single man, so six
	// steps of 116 / 6 pixels.
	families := []Family_Group{{0, 2}, {2, 2}}
	gaps: [5]int
	house_family_gaps(5, families, gaps[:])
	testing.expect_value(t, gaps, [5]int{0, 0, 1, 1, 2})
	xs: [5]int
	for i in 0 ..< 5 { xs[i] = house_family_person_x(i, 5, 156, gaps[i], gaps[4]) }
	testing.expect_value(t, xs, [5]int{20, 39, 78, 97, 136})
	// Without families the box spreads its figures as the original does.
	for i in 0 ..< 5 { testing.expect_value(t, house_family_person_x(i, 5, 156, 0, 0), house_person_x(i, 5, 156)) }
	// The blocks keep clear of each other and inside the box.
	step := int(house_family_step(5, 156, 2))
	ax, aw := house_family_block(xs[0], xs[1], step, 156)
	bx, _ := house_family_block(xs[2], xs[3], step, 156)
	testing.expect(t, ax >= 1 && ax + aw < bx)
}

@(test)
school_pupil_falls_back_to_the_first :: proc(t: ^testing.T) {
	pupils := []int{12, 7, 30}
	testing.expect_value(t, house_school_pupil_slot(pupils, 7, true), 1)
	testing.expect_value(t, house_school_pupil_slot(pupils, 30, true), 2)
	// None chosen, or the chosen one no longer studies here: the first.
	testing.expect_value(t, house_school_pupil_slot(pupils, 0, false), 0)
	testing.expect_value(t, house_school_pupil_slot(pupils, 5, true), 0)
	testing.expect_value(t, house_school_pupil_slot([]int{}, 7, true), -1)

	// A new pupil clears the course row; the same one keeps it.
	window := House_Window{house = 4, pupil = 7, has_pupil = true, course = 16, has_course = true}
	house_select_pupil(&window, 7, true)
	testing.expect(t, window.has_course)
	house_select_pupil(&window, 12, true)
	testing.expect(t, !window.has_course)
	testing.expect_value(t, window.pupil, 12)
	window.has_course = true
	house_select_pupil(&window, -1, false)
	testing.expect(t, !window.has_pupil)
	testing.expect(t, !window.has_course)
}

@(test)
ingame_list_geometry_of_the_school_list :: proc(t: ^testing.T) {
	list := HOUSE_SCHOOL_LIST
	testing.expect_value(t, ingame_list_visible_rows(list), 14)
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

}

@(test)
school_list_scrolls_by_pixels :: proc(t: ^testing.T) {
	list := HOUSE_SCHOOL_LIST
	// 20 rows are 240 pixels in a 170-pixel box: the offset runs from 0 down
	// to h - total - 1 = -71 (0x4493bd), and h - total itself becomes -71.
	testing.expect_value(t, ingame_list_clamp_offset(list, 5, 20), 0)
	testing.expect_value(t, ingame_list_clamp_offset(list, -69, 20), -69)
	testing.expect_value(t, ingame_list_clamp_offset(list, -70, 20), -71)
	testing.expect_value(t, ingame_list_clamp_offset(list, -200, 20), -71)
	// Rows that fit keep it at 0 (0x4493a2).
	testing.expect_value(t, ingame_list_clamp_offset(list, -30, 14), 0)

	// A wheel step or arrow click moves h/3 = 56 pixels (0x448dd4, 0x448e0f).
	origin := rl.Vector2{500, 150}
	offset := 0
	testing.expect(t, ingame_list_scroll_offset(list, &offset, 20, origin, 1, Game_Pointer{position = origin + rl.Vector2{150, 200}, wheel = -1}))
	testing.expect_value(t, offset, -56)
	_, down := ingame_list_arrows(list)
	testing.expect(t, ingame_list_scroll_offset(list, &offset, 20, origin, 1, Game_Pointer{position = origin + rl.Vector2{f32(down[0]), f32(down[1])}, left_pressed = true}))
	testing.expect_value(t, offset, -71)
	testing.expect(t, ingame_list_scroll_offset(list, &offset, 20, origin, 1, Game_Pointer{position = origin + rl.Vector2{150, 200}, wheel = 1}))
	testing.expect_value(t, offset, -15)
	testing.expect(t, !ingame_list_scroll_offset(list, &offset, 14, origin, 1, Game_Pointer{position = origin + rl.Vector2{150, 200}, wheel = 1}))

	// Rows are hit through the offset: at -15 row 0 is hidden and row 1 starts
	// 3 pixels above the box.
	row, ok := ingame_list_row_at_offset(list, origin, 1, -15, 20, origin + rl.Vector2{120, 151 + 2})
	testing.expect(t, ok)
	testing.expect_value(t, row, 1)
	row, ok = ingame_list_row_at_offset(list, origin, 1, 0, 20, origin + rl.Vector2{120, 151 + 12 * 3 + 5})
	testing.expect(t, ok)
	testing.expect_value(t, row, 3)
	_, ok = ingame_list_row_at_offset(list, origin, 1, 0, 3, origin + rl.Vector2{120, 151 + 12 * 3 + 5})
	testing.expect(t, !ok)
}

@(test)
school_rows_sort_ignoring_case :: proc(t: ^testing.T) {
	testing.expect(t, text_less_fold("[ Armourer", "[ bowmaker"))
	testing.expect(t, text_less_fold("[ gold digger", "[ Goldsmith"))
	testing.expect(t, !text_less_fold("[ Weaver", "[ weaver"))
	testing.expect(t, text_less_fold("[ Potter", "[ Potters"))
}

@(test)
site_material_lines_count_what_arrived :: proc(t: ^testing.T) {
	// One wood built in and one lying there of three; no pelt yet.
	testing.expect_value(t, site_material_line("Wood", 1, 1, 3), "Wood: 2/3 (1 here)")
	testing.expect_value(t, site_material_line("Pelt", 0, 0, 1), "Pelt: 0/1")
	testing.expect_value(t, site_material_line("Stone", 2, 0, 2), "Stone: 2/2")
}
