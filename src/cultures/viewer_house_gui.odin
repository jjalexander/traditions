package cultures

import "core:fmt"
import rl "vendor:raylib"

// The original's window for a selected house, drawn with its own art at the
// screen's bottom-right corner as the settler window is (viewer_settler_gui.odin).
// Cultures.exe builds it in 0x450615, draws the frame and the live view's bevel
// in 0x44aec9 and the kind's content through the jump at 0x44af7b. 0x44cbc7
// picks the kind from the house type's State flags (houses.cif, type +0x48):
//
// - State 8, storage: the player's own (mode 7) or another player's, which
//   shows the trade window instead (mode 8).
// - State 32, school (mode 9); State 64, barracks (mode 10).
// - State 1, dwelling (mode 5); State 2, workshop (mode 6); anything else, the
//   well for one (mode 12, drawn as a workshop).
// - A construction site (house byte & 4) has a window of its own (mode 11); the
//   session's houses all stand finished, so it never opens here.
//
// Every kind has the close box, a live view of the house, the house's name and
// a function bar; most add a box of figures, one per person holding a place in
// the house (people control 0x4483e9). The player's storage adds its capacity,
// the school its pupils and the trades it teaches.
//
// Left out, because the session does not model what they show: the condition
// bar under the name (house +0x52 over a maximum by house level, 0x44f1a8), the
// goods rows with their counts and arrows (0x44efe5), the dwelling's household
// goods icons (0x44f27e), Production with its - / + buttons (0x450862),
// "Required goods" and the storage's goods list and limit buttons (0x44f6f2,
// 0x450b47), the defence-mode icon and line (0x44f16c, 0x44f124), the
// trade window's offers (0x44faaf) and the barracks' recruits (0x44ff38). Of the
// function bar only Jump to house is carried out (a click on the live view does
// the same); the defence, trade offers, online help and burn buttons leave
// their slots empty.

House_Window_Kind :: enum {
	Dwelling,        // mode 5 (0x44f27e)
	Workshop,        // mode 6 (0x44f5d5)
	Storage,         // mode 7 (0x44f6f2)
	Foreign_Storage, // mode 8 (0x44faaf)
	School,          // mode 9 (0x44fce9)
	Barracks,        // mode 10 (0x44ff38)
	Other,           // mode 12 (0x44f5d5)
}

HOUSE_STATE_DWELLING :: 1
HOUSE_STATE_WORKPLACE :: 2
HOUSE_STATE_STORAGE :: 8
HOUSE_STATE_SCHOOL :: 32
HOUSE_STATE_BARRACKS :: 64
HOUSE_STATE_DEFENDED :: 128

// house_window_kind follows 0x44cc5c's tests in their order.
house_window_kind :: proc(state: int, local: bool) -> House_Window_Kind {
	switch {
	case state & HOUSE_STATE_STORAGE != 0: return local ? .Storage : .Foreign_Storage
	case state & HOUSE_STATE_SCHOOL != 0: return .School
	case state & HOUSE_STATE_BARRACKS != 0: return .Barracks
	case state & HOUSE_STATE_DWELLING != 0: return .Dwelling
	case state & HOUSE_STATE_WORKPLACE != 0: return .Workshop
	}
	return .Other
}

// House_Panel is a kind's row of the panel table at 0x4b2be8 (size, frame
// sprite, live view rect, people rect), with the overlay sprite and the name's
// place from its draw routine.
House_Panel :: struct {
	width, height: int,
	sprite:        int,
	view:          [4]int,
	people:        [4]int,
	has_people:    bool,
	// A second sprite drawn at (0, 0) over the frame, -1 for none.
	overlay:       int,
	name_x:        int,
	name_y:        int,
	// The name starts the info lines (0x451e28); the trade window draws it as
	// one plain text instead (0x44fafe).
	name_lines:    bool,
}

@(private = "file")
SMALL_HOUSE_PANEL :: House_Panel{
	width = 212, height = 344, sprite = 134, view = {31, 19, 144, 144}, people = {25, 255, 156, 54}, has_people = true,
	overlay = -1, name_x = 29, name_y = 175, name_lines = true,
}

HOUSE_PANELS := [House_Window_Kind]House_Panel{
	.Dwelling        = {
		width = 212, height = 344, sprite = 134, view = {31, 19, 144, 144}, people = {25, 255, 156, 54}, has_people = true,
		overlay = 135, name_x = 29, name_y = 175, name_lines = true,
	},
	.Workshop        = SMALL_HOUSE_PANEL,
	.Storage         = {
		width = 300, height = 450, sprite = 136, view = {27, 17, 132, 128}, people = {101, 353, 167, 57}, has_people = true,
		overlay = -1, name_x = 173, name_y = 20, name_lines = true,
	},
	.Foreign_Storage = {
		width = 192, height = 370, sprite = 156, view = {26, 15, 132, 128},
		overlay = -1, name_x = 28, name_y = 149,
	},
	.School          = {
		width = 300, height = 450, sprite = 162, view = {28, 15, 132, 128}, people = {40, 355, 220, 54}, has_people = true,
		overlay = 163, name_x = 172, name_y = 22, name_lines = true,
	},
	.Barracks        = {
		width = 300, height = 450, sprite = 162, view = {26, 13, 128, 128}, people = {35, 355, 220, 54}, has_people = true,
		overlay = -1, name_x = 172, name_y = 20, name_lines = true,
	},
	.Other           = SMALL_HOUSE_PANEL,
}

// house_window_origin anchors the window to the screen's bottom-right corner
// (0x44cd60), as the settler window.
house_window_origin :: proc(kind: House_Window_Kind, screen_width, screen_height: i32, scale: i32) -> rl.Vector2 {
	panel := HOUSE_PANELS[kind]
	return rl.Vector2{f32(screen_width - i32(panel.width) * scale), f32(screen_height - i32(panel.height) * scale)}
}

House_Button :: enum {
	Close,
	Jump_To_House,
}

House_Gui_Button :: struct {
	id:         House_Button,
	sprite:     int,
	x, y, w, h: int,
}

House_Buttons :: struct {
	buttons: [len(House_Button)]House_Gui_Button,
	count:   int,
}

// house_window_buttons lists the close box (w-29, 10, sprite 122, 0x44bcb1)
// and the function bar: 20-pixel slots from x = 15 at h-30, one per command of
// 0x44c910 found in the house button table 0x4b36b0. The player's own house
// lists Toggle defence mode (153) for a defended house, Trade offers (154) for a
// storage when trading is on ([0x4bcdb1], not traced, taken as off), then Jump
// to house (125), Online help (288) and Burn house (144); another player's
// house lists Jump to house alone. Only the jump is carried out here; the
// others keep their slots, so the jump stays where the original puts it.
house_window_buttons :: proc(kind: House_Window_Kind, local: bool, state: int) -> (list: House_Buttons) {
	panel := HOUSE_PANELS[kind]
	list.buttons[0] = House_Gui_Button{id = .Close, sprite = 122, x = panel.width - 29, y = 10, w = 19, h = 19}
	slot := local && state & HOUSE_STATE_DEFENDED != 0 ? 1 : 0
	list.buttons[1] = House_Gui_Button{id = .Jump_To_House, sprite = 125, x = 15 + 20 * slot, y = panel.height - 30, w = 20, h = 20}
	list.count = 2
	return
}

// Ingame_List is a listbox's rectangle (0x448c90). Rows are 12 pixels from its
// top; a list longer than the box is narrowed by 20 for the arrows and scrolls
// a third of its height per arrow click or wheel step (0x448e0f, 0x448dd4).
Ingame_List :: struct {
	x, y, w, h: int,
}

ingame_list_visible_rows :: proc(list: Ingame_List) -> int { return list.h / INGAME_ROW }

ingame_list_scroll_rows :: proc(list: Ingame_List) -> int { return list.h / 3 / INGAME_ROW }

ingame_list_row_width :: proc(list: Ingame_List, count: int) -> int {
	return count > ingame_list_visible_rows(list) ? list.w - 20 : list.w
}

ingame_list_clamp_first :: proc(list: Ingame_List, first, count: int) -> int {
	return clamp(first, 0, max(count - ingame_list_visible_rows(list), 0))
}

// ingame_list_row_at is the row under a window point, if a shown row is there.
ingame_list_row_at :: proc(list: Ingame_List, origin: rl.Vector2, scale: i32, first, count: int, pointer: rl.Vector2) -> (row: int, ok: bool) {
	shown := min(count - first, ingame_list_visible_rows(list))
	if shown <= 0 || !panel_hit(origin, scale, list.x, list.y, ingame_list_row_width(list, count), shown * INGAME_ROW, pointer) { return -1, false }
	return first + int((pointer.y - origin.y) / f32(scale) - f32(list.y)) / INGAME_ROW, true
}

// The scroll arrows sit 10 pixels in from the box's right corners.
ingame_list_arrows :: proc(list: Ingame_List) -> (up, down: [2]int) {
	return {list.x + list.w - 10, list.y + 10}, {list.x + list.w - 10, list.y + list.h - 10}
}

// ingame_list_scroll applies a wheel step or a click on an arrow to the first
// shown row; it reports whether the pointer used an arrow or the wheel.
ingame_list_scroll :: proc(list: Ingame_List, first: ^int, count: int, origin: rl.Vector2, scale: i32, pointer: Game_Pointer) -> bool {
	if count <= ingame_list_visible_rows(list) || !panel_hit(origin, scale, list.x, list.y, list.w, list.h, pointer.position) { return false }
	step := ingame_list_scroll_rows(list)
	if pointer.wheel != 0 {
		first^ = ingame_list_clamp_first(list, first^ + (pointer.wheel > 0 ? -step : step), count)
		return true
	}
	if !pointer.left_pressed { return false }
	up, down := ingame_list_arrows(list)
	switch {
	case panel_hit(origin, scale, up[0] - 8, up[1] - 8, 16, 16, pointer.position): first^ = ingame_list_clamp_first(list, first^ - step, count)
	case panel_hit(origin, scale, down[0] - 8, down[1] - 8, 16, 16, pointer.position): first^ = ingame_list_clamp_first(list, first^ + step, count)
	case: return false
	}
	return true
}

// The school's course list (0x450955), its pupils' slots and the figures in
// them (0x44fce9): at most three pupils, the first one selected (0x451030).
HOUSE_SCHOOL_LIST :: Ingame_List{107, 151, 162, 170}
HOUSE_SCHOOL_PUPILS :: 3
HOUSE_SCHOOL_SLOT := [4]int{34, 148, 63, 58}
HOUSE_SCHOOL_SLOT_STEP :: 61
HOUSE_SCHOOL_FIGURE := [2]int{55, 190}
HOUSE_SCHOOL_BAR := [4]int{44, 195, 45, 8}
// The school lists master jobs 0..48 its owner's tribe holds (0x417895).
HOUSE_SCHOOL_JOBS :: 49
// Outline colour of the selected list row or pupil slot: entry 48, white
// (0x4638e8); the one under the pointer takes INGAME_HOVER_OUTLINE_INDEX.
INGAME_SELECTED_OUTLINE_INDEX :: 48

// The people box holds at most 50 figures (0x448a8f).
HOUSE_PEOPLE_MAX :: 50

// "Capacity %d", the storage window's line after the condition bar (0x44f782).
TEXT_HOUSE_CAPACITY :: 329

// house_person_rank orders the figures (0x448995): workers before carriers,
// carriers before pupils (place flags 0x08, 0x40 and 0x20 rank 100, 200 and
// 300), and those who only stay at the house last, as the original's visitors
// (the house's own list, 1000).
house_person_rank :: proc(slot: Workplace_Slot) -> int {
	switch slot {
	case .Worker: return 100
	case .Carrier: return 200
	case .Student: return 300
	case .Visitor, .None: return 1000
	}
	return 1000
}

// house_people lists the settlers at a workplace in the box's order: by rank,
// then by the place each holds, then by settler, as the original's bubble sort
// keeps its place order among equals.
house_people :: proc(settlers: []Job_Settler, workplace: int, list: ^[dynamic]int) {
	clear(list)
	if workplace < 0 { return }
	before :: proc(a, b: ^Job_Settler, a_index, b_index: int) -> bool {
		ra, rb := house_person_rank(a.slot), house_person_rank(b.slot)
		if ra != rb { return ra < rb }
		if a.place != b.place { return a.place < b.place }
		return a_index < b_index
	}
	for &settler, i in settlers {
		if settler.workplace != workplace || len(list) >= HOUSE_PEOPLE_MAX { continue }
		append(list, i)
		for j := len(list) - 1; j > 0; j -= 1 {
			if !before(&settlers[list[j]], &settlers[list[j - 1]], list[j], list[j - 1]) { break }
			list[j], list[j - 1] = list[j - 1], list[j]
		}
	}
}

// house_person_x is a figure's x in the people box (0x448ca5): the first at 20,
// the rest spread over the box's width less 40, at most 30 apart, each place
// truncated from a running float sum.
house_person_x :: proc(index, count, width: int) -> int {
	if count <= 1 { return 20 }
	step := f32(width - 40) / f32(count - 1)
	if step > 30 { step = 30 }
	x := f64(20)
	for _ in 0 ..< index { x += f64(step) }
	return int(x)
}

// House_Window keeps the school list's scroll for the house it was opened on.
House_Window :: struct {
	house: int,
	first: int,
}

// viewer_house_window names the selected house when its window is shown: in a
// running session, outside the technology chart.
viewer_house_window :: proc(viewer: ^Viewer) -> (index: int, ok: bool) {
	jobs := &viewer.jobs
	if viewer.mode != .Game || !jobs.active || jobs.chart || viewer.loading { return -1, false }
	index = viewer.selected_house
	if index < 0 || index >= len(viewer.map_view.mission_houses) { return -1, false }
	if jobs.house.house != index { jobs.house = House_Window{house = index} }
	return index, true
}

house_state :: proc(viewer: ^Viewer, index: int) -> int {
	house := viewer.map_view.mission_houses[index]
	set := &viewer.map_view.house_set
	if house.house < 0 || house.house >= len(set.houses) { return 0 }
	return set.houses[house.house].state
}

house_kind :: proc(viewer: ^Viewer, index: int) -> House_Window_Kind {
	return house_window_kind(house_state(viewer, index), viewer.map_view.mission_houses[index].player == LOCAL_PLAYER)
}

// house_workplace is the session's entry for a mission house; both come from
// the script's placements, so they are matched by cell.
house_workplace :: proc(viewer: ^Viewer, index: int) -> int {
	house := viewer.map_view.mission_houses[index]
	for &place, i in viewer.jobs.session.workplaces {
		if place.x == house.x && place.y == house.y { return i }
	}
	return -1
}

// house_display_name is the type's NameText row of ongame_houses (0x404220).
house_display_name :: proc(viewer: ^Viewer, index: int) -> string {
	jobs := &viewer.jobs
	house := viewer.map_view.mission_houses[index]
	set := &viewer.map_view.house_set
	if house.house < 0 || house.house >= len(set.houses) { return "?" }
	if house.house < len(jobs.session.book.houses) {
		jobs_house := &jobs.session.book.houses[house.house]
		if jobs.has_house_names && jobs_house.has_name_text {
			if name, found := language_table_entry(&jobs.house_names, jobs_house.name_text); found { return name }
		}
	}
	return set.houses[house.house].name
}

// house_view_centre is the point 0x44ce24 gives the live view and Jump to
// house: the cell two rows above the house's own.
house_view_centre :: proc(viewer: ^Viewer, index: int) -> rl.Vector2 {
	house := viewer.map_view.mission_houses[index]
	world := map_cell_world(&viewer.map_view, house.x, house.y - 2)
	return rl.Vector2{f32(world.x), f32(world.y)}
}

// house_school_rows lists the master jobs the school teaches, the owner's
// tribe's (0x450f2a), sorted by name ignoring case as the listbox sorts its
// rows (0x4492ad, _stricmp).
house_school_rows :: proc(jobs: ^Job_View, player: int, rows: ^[dynamic]int) {
	clear(rows)
	if player < 0 || player >= MAX_JOB_PLAYERS { return }
	tribe := &jobs.session.tribes[player]
	for job in 0 ..< HOUSE_SCHOOL_JOBS {
		if !job_set_has(tribe.mastered, job) { continue }
		if _, known := job_type_for(&jobs.session.book, job); !known { continue }
		append(rows, job)
		for i := len(rows) - 1; i > 0; i -= 1 {
			if !text_less_fold(job_raw_name(jobs, rows[i]), job_raw_name(jobs, rows[i - 1])) { break }
			rows[i], rows[i - 1] = rows[i - 1], rows[i]
		}
	}
}

// text_less_fold compares as _stricmp does: A-Z folded to lower case.
text_less_fold :: proc(a, b: string) -> bool {
	fold :: proc(c: u8) -> u8 { return c >= 'A' && c <= 'Z' ? c + 32 : c }
	for i in 0 ..< min(len(a), len(b)) {
		ca, cb := fold(a[i]), fold(b[i])
		if ca != cb { return ca < cb }
	}
	return len(a) < len(b)
}

// house_pupils are the settlers studying at the house, in the box's order.
@(private = "file")
house_pupils :: proc(settlers: []Job_Settler, people: []int) -> (pupils: [HOUSE_SCHOOL_PUPILS]int, count: int) {
	for settler in people {
		if settlers[settler].slot != .Student { continue }
		pupils[count] = settler
		count += 1
		if count == HOUSE_SCHOOL_PUPILS { break }
	}
	return
}

// house_person_label is a figure's hover text (0x448686): the name, and for a
// man ", " and his trade.
house_person_label :: proc(jobs: ^Job_View, settler: int) -> string {
	entry := &jobs.session.settlers[settler]
	class := settler_class(&jobs.session.book, entry.jobs.job)
	name, named := job_settler_name(jobs, settler)
	if !named {
		switch class {
		case .Man, .Soldier: name = ingame_text(&jobs.gui, .Misc, TEXT_MAN)
		case .Woman: name = ingame_text(&jobs.gui, .Misc, TEXT_WOMAN)
		case .Child: name = ingame_text(&jobs.gui, .Misc, TEXT_CHILD)
		}
	}
	if class == .Man || class == .Soldier { return fmt.tprintf("%s, %s", name, job_raw_name(jobs, entry.jobs.job)) }
	return name
}

// house_figure_point is the window point a figure stands on: its feet 15
// pixels above the people box's bottom (0x448469), or in a pupil's slot.
@(private = "file")
house_figure_point :: proc(origin: rl.Vector2, scale: i32, x, y: int) -> rl.Vector2 {
	return origin + rl.Vector2{f32(x), f32(y)} * f32(scale)
}

// house_figure_texture is the body a settler is drawn with now.
@(private = "file")
house_figure_texture :: proc(viewer: ^Viewer, settler: int) -> (draw_index, texture: int, ok: bool) {
	draw_index = settler_draw_index(viewer, settler)
	if draw_index < 0 { return -1, 0, false }
	texture, ok = creature_texture(&viewer.map_view, &viewer.assets, draw_index, viewer.map_view.mission_creature_draws[draw_index].frame, false)
	return
}

// draw_house_figure draws a settler as the main view does, body, head and cap,
// without his shadow, at the window point and the GUI scale. The original
// draws a person standing outside in his current frame (0x413c51), and the
// figure under the pointer in the selection's pulsing light (flag 8, 0x4136ec).
@(private = "file")
draw_house_figure :: proc(viewer: ^Viewer, settler: int, point: rl.Vector2, scale: i32, hovered: bool) {
	view := &viewer.map_view
	draw_index, body, ok := house_figure_texture(viewer, settler)
	if !ok { return }
	zoom := f32(scale)
	brightness := hovered ? selection_body_brightness(view) : 1
	draw_lit_sprite(view, &view.textures[body], point, zoom, brightness)
	draw := view.mission_creature_draws[draw_index]
	if draw.head == OVERLAY_NONE && draw.cap == OVERLAY_NONE && draw.job_hat == OVERLAY_NONE { return }
	if head, head_ok := creature_overlay_texture(view, &viewer.assets, draw_index, draw.frame, MAP_LAYER_HEAD); head_ok {
		draw_lit_sprite(view, &view.textures[head], point, zoom, brightness)
	}
	if cap, cap_ok := creature_overlay_texture(view, &viewer.assets, draw_index, draw.frame, MAP_LAYER_CAP); cap_ok {
		draw_lit_sprite(view, &view.textures[cap], point, zoom, brightness)
	}
}

// house_figure_at is the figure under a window point, the last drawn first
// (0x4485c5 tests from the last entry), by its body's rectangle.
@(private = "file")
house_figure_at :: proc(viewer: ^Viewer, settlers: []int, points: []rl.Vector2, scale: i32, pointer: rl.Vector2) -> (settler: int, ok: bool) {
	for i := len(settlers) - 1; i >= 0; i -= 1 {
		_, body, found := house_figure_texture(viewer, settlers[i])
		if !found { continue }
		if rl.CheckCollisionPointRec(pointer, mission_creature_rect(&viewer.map_view.textures[body], points[i], f32(scale))) { return settlers[i], true }
	}
	return -1, false
}

// House_Figures are the figures a window shows: the people box's, then the
// school's pupils, with their window points.
@(private = "file")
House_Figures :: struct {
	settlers: [dynamic]int,
	points:   [dynamic]rl.Vector2,
}

@(private = "file")
house_figures :: proc(viewer: ^Viewer, index: int, origin: rl.Vector2, scale: i32, allocator := context.temp_allocator) -> (figures: House_Figures, people: [dynamic]int) {
	figures.settlers = make([dynamic]int, allocator)
	figures.points = make([dynamic]rl.Vector2, allocator)
	people = make([dynamic]int, allocator)
	settlers := viewer.jobs.session.settlers[:]
	house_people(settlers, house_workplace(viewer, index), &people)
	panel := HOUSE_PANELS[house_kind(viewer, index)]
	if panel.has_people {
		box := panel.people
		for settler, i in people {
			append(&figures.settlers, settler)
			append(&figures.points, house_figure_point(origin, scale, box[0] + house_person_x(i, len(people), box[2]), box[1] + box[3] - 15))
		}
	}
	if house_kind(viewer, index) == .School {
		pupils, count := house_pupils(settlers, people[:])
		for k in 0 ..< count {
			append(&figures.settlers, pupils[k])
			append(&figures.points, house_figure_point(origin, scale, HOUSE_SCHOOL_FIGURE[0], HOUSE_SCHOOL_FIGURE[1] + HOUSE_SCHOOL_SLOT_STEP * k))
		}
	}
	return
}

// house_gui_pointer gives the pointer to the selected house's window and
// reports whether it took it, so clicks on the window do not reach the map.
house_gui_pointer :: proc(viewer: ^Viewer, pointer: Game_Pointer, screen_width, screen_height: i32) -> bool {
	index, shown := viewer_house_window(viewer)
	if !shown { return false }
	jobs := &viewer.jobs
	kind := house_kind(viewer, index)
	panel := HOUSE_PANELS[kind]
	scale := ingame_gui_scale(screen_height)
	origin := house_window_origin(kind, screen_width, screen_height, scale)
	position := pointer.position
	if !panel_hit(origin, scale, 0, 0, panel.width, panel.height, position) { return false }
	house := viewer.map_view.mission_houses[index]
	if kind == .School {
		rows := make([dynamic]int, context.temp_allocator)
		house_school_rows(jobs, house.player, &rows)
		if ingame_list_scroll(HOUSE_SCHOOL_LIST, &jobs.house.first, len(rows), origin, scale, pointer) { return true }
	}
	if !pointer.left_pressed { return true }
	list := house_window_buttons(kind, house.player == LOCAL_PLAYER, house_state(viewer, index))
	for button in list.buttons[:list.count] {
		if !panel_hit(origin, scale, button.x, button.y, button.w, button.h, position) { continue }
		switch button.id {
		case .Close: viewer_select_house(viewer, -1)
		case .Jump_To_House:
			centre := house_view_centre(viewer, index)
			viewer_centre_on_world(viewer, centre.x, centre.y)
		}
		return true
	}
	// A click on the live view jumps to the house as well (control 0xc358).
	if panel_hit(origin, scale, panel.view[0], panel.view[1], panel.view[2], panel.view[3], position) {
		centre := house_view_centre(viewer, index)
		viewer_centre_on_world(viewer, centre.x, centre.y)
		return true
	}
	// A click on one of the player's people selects him (0x44b503).
	figures, _ := house_figures(viewer, index, origin, scale)
	if settler, on_figure := house_figure_at(viewer, figures.settlers[:], figures.points[:], scale, position); on_figure {
		if jobs.session.settlers[settler].player == LOCAL_PLAYER { viewer_select_creature(viewer, settler_draw_index(viewer, settler)) }
	}
	return true
}

// prepare_house_gui renders the selected house's live view and readies its
// figures' textures, outside any other target.
prepare_house_gui :: proc(viewer: ^Viewer, time: f64) {
	index, shown := viewer_house_window(viewer)
	if !shown || !job_gui_ready(viewer) { return }
	panel := HOUSE_PANELS[house_kind(viewer, index)]
	render_mini_view(viewer, i32(panel.view[2] - 2), i32(panel.view[3] - 2), house_view_centre(viewer, index), time)
	people := make([dynamic]int, context.temp_allocator)
	house_people(viewer.jobs.session.settlers[:], house_workplace(viewer, index), &people)
	view := &viewer.map_view
	for settler in people {
		draw_index, _, ok := house_figure_texture(viewer, settler)
		if !ok { continue }
		frame := view.mission_creature_draws[draw_index].frame
		_, _ = creature_overlay_texture(view, &viewer.assets, draw_index, frame, MAP_LAYER_HEAD)
		_, _ = creature_overlay_texture(view, &viewer.assets, draw_index, frame, MAP_LAYER_CAP)
	}
}

draw_house_window :: proc(viewer: ^Viewer, index: int, screen_width, screen_height: i32) {
	jobs := &viewer.jobs
	gui := &jobs.gui
	assets := &viewer.assets
	house := viewer.map_view.mission_houses[index]
	kind := house_kind(viewer, index)
	panel := HOUSE_PANELS[kind]
	scale := ingame_gui_scale(screen_height)
	origin := house_window_origin(kind, screen_width, screen_height, scale)
	s := f32(scale)
	pointer := jobs.last_pointer
	draw_ingame_sprite(gui, assets, panel.sprite, origin, 0, 0, scale)

	// The live view's bevel is the parent's (0x44af66); the kind's overlay
	// follows, and the live view, a child window, is drawn over both.
	v := panel.view
	draw_ingame_bevel(gui, origin, v[0], v[1], v[2], v[3], scale)
	if panel.overlay >= 0 { draw_ingame_sprite(gui, assets, panel.overlay, origin, 0, 0, scale) }
	if jobs.mini_view.id != 0 && jobs.mini_view.texture.width == i32(v[2] - 2) && jobs.mini_view.texture.height == i32(v[3] - 2) {
		texture := jobs.mini_view.texture
		source := rl.Rectangle{0, 0, f32(texture.width), -f32(texture.height)}
		destination := rl.Rectangle{origin.x + f32(v[0] + 1) * s, origin.y + f32(v[1] + 1) * s, f32(texture.width) * s, f32(texture.height) * s}
		rl.DrawTexturePro(texture, source, destination, rl.Vector2{}, 0, rl.WHITE)
	}

	name := house_display_name(viewer, index)
	if panel.name_lines {
		lines := Ingame_Lines{left = panel.name_x, right = panel.width - 20, y = panel.name_y}
		draw_ingame_line(gui, origin, scale, &lines, name)
		// The player's storage goes on below the condition bar's row (left out,
		// 0x451fc1) with "Capacity %d": its store's Level x 100 (0x44f77d,
		// 0x41a419, the store set up at 0x45d625).
		if kind == .Storage {
			lines.y += INGAME_ROW
			capacity := storage_capacity(&viewer.map_view.house_set, house.house)
			draw_ingame_line(gui, origin, scale, &lines, fmt.tprintf(ingame_text(gui, .Misc, TEXT_HOUSE_CAPACITY), capacity))
		}
	} else {
		_ = draw_ingame_text(gui, .Small, .White, origin, panel.name_x, panel.name_y, name, scale)
	}

	figures, people := house_figures(viewer, index, origin, scale)
	session := &jobs.session
	if kind == .School {
		pupils, pupil_count := house_pupils(session.settlers[:], people[:])
		// Pupil slots: the one under the pointer outlined grey, the selected (first)
		// one white, then each pupil's study bar (0x44fd88-0x44feea).
		for k in 0 ..< pupil_count {
			slot := HOUSE_SCHOOL_SLOT
			y := slot[1] + HOUSE_SCHOOL_SLOT_STEP * k
			if panel_hit(origin, scale, slot[0], y, slot[2], slot[3], pointer) { draw_ingame_outline(origin, slot[0], y, slot[2], slot[3], scale, gui.palette[INGAME_HOVER_OUTLINE_INDEX]) }
			if k == 0 { draw_ingame_outline(origin, slot[0], y, slot[2], slot[3], scale, gui.palette[INGAME_SELECTED_OUTLINE_INDEX]) }
			entry := &session.settlers[pupils[k]]
			if entry.jobs.studying {
				bar := HOUSE_SCHOOL_BAR
				draw_ingame_bar(gui, origin, bar[0], bar[1] + HOUSE_SCHOOL_SLOT_STEP * k, bar[2], bar[3], study_percent(&entry.jobs), scale)
			}
		}

		// The course list: crowned master names, gold where the selected pupil may
		// learn the trade (row flag, style 4), white otherwise (0x448fe8).
		rows := make([dynamic]int, context.temp_allocator)
		house_school_rows(jobs, house.player, &rows)
		list := HOUSE_SCHOOL_LIST
		count := len(rows)
		jobs.house.first = ingame_list_clamp_first(list, jobs.house.first, count)
		width := ingame_list_row_width(list, count)
		hovered, on_row := ingame_list_row_at(list, origin, scale, jobs.house.first, count, pointer)
		tribe := &session.tribes[clamp(house.player, 0, MAX_JOB_PLAYERS - 1)]
		for row in jobs.house.first ..< min(count, jobs.house.first + ingame_list_visible_rows(list)) {
			master := rows[row]
			gold := false
			if pupil_count > 0 {
				if trainee, ok := job_trainee(&session.book, master); ok { gold = school_teaches(&session.book, tribe, &session.settlers[pupils[0]].jobs, trainee) }
			}
			y := list.y + (row - jobs.house.first) * INGAME_ROW
			_ = draw_ingame_text(gui, .Small, gold ? .Gold : .White, origin, list.x + 3, y + 1, job_raw_name(jobs, master), scale)
			if on_row && row == hovered { draw_ingame_outline(origin, list.x, y, width, INGAME_ROW, scale, gui.palette[INGAME_HOVER_OUTLINE_INDEX]) }
		}
		if count > ingame_list_visible_rows(list) {
			up, down := ingame_list_arrows(list)
			for arrow, i in ([2][2]int{up, down}) {
				sprite := i == 0 ? 170 : 171
				state := button_state(jobs, panel_hit(origin, scale, arrow[0] - 8, arrow[1] - 8, 16, 16, pointer))
				draw_ingame_sprite(gui, assets, sprite, origin, arrow[0], arrow[1], scale, "", true)
				draw_ingame_sprite(gui, assets, sprite, origin, arrow[0], arrow[1], scale, ingame_button_remap(.Yellow, state))
			}
		}
	}

	// Figures: the people box, clipped to it, the one under the pointer lit
	// (0x448537); then the pupils in their slots, the selected one lit (0x44fef6).
	box_count := panel.has_people ? len(people) : 0
	hovered, on_figure := house_figure_at(viewer, figures.settlers[:box_count], figures.points[:box_count], scale, pointer)
	if box_count > 0 {
		box := panel.people
		rl.BeginScissorMode(i32(origin.x + f32(box[0]) * s), i32(origin.y + f32(box[1]) * s), i32(f32(box[2]) * s), i32(f32(box[3]) * s))
		for i in 0 ..< box_count { draw_house_figure(viewer, figures.settlers[i], figures.points[i], scale, on_figure && figures.settlers[i] == hovered) }
		rl.EndScissorMode()
	}
	for i in box_count ..< len(figures.settlers) { draw_house_figure(viewer, figures.settlers[i], figures.points[i], scale, i == box_count) }

	list := house_window_buttons(kind, house.player == LOCAL_PLAYER, house_state(viewer, index))
	for button in list.buttons[:list.count] {
		state := button_state(jobs, panel_hit(origin, scale, button.x, button.y, button.w, button.h, pointer))
		draw_ingame_button(gui, assets, button.sprite, origin, button.x, button.y, button.w, button.h, scale, .Small, state)
	}

	// The hover text of the figure under the pointer.
	if settler, on_figure := house_figure_at(viewer, figures.settlers[:], figures.points[:], scale, pointer); on_figure {
		draw_ingame_tooltip(gui, house_person_label(jobs, settler), pointer, screen_width, screen_height, scale)
	}
}

// draw_ingame_tooltip writes a hover text in the tooltip style (style 6) at
// the mouse, y+25, centred and kept on the screen; the picking hint
// (draw_picking_hint) sits one line below this place.
draw_ingame_tooltip :: proc(gui: ^Ingame_Gui, text: string, pointer: rl.Vector2, screen_width, screen_height: i32, scale: i32) {
	width := ingame_text_width(gui, .Medium, text)
	s := f32(scale)
	origin := rl.Vector2{pointer.x - f32(3 + width / 2) * s, pointer.y + 25 * s}
	origin.x = clamp(origin.x, 0, max(f32(screen_width) - f32(width + 6) * s, 0))
	origin.y = clamp(origin.y, 0, max(f32(screen_height) - 16 * s, 0))
	draw_ingame_rect(origin, 0, 0, width + 6, 16, scale, rl.Color{0, 0, 0, 160})
	_ = draw_ingame_text(gui, .Medium, .White, origin, 3, 2, text, scale)
}

// smoke_house_window selects a mission house, captures its window at the
// window's size (`<path>.png`) and at 1920x1080, where it is drawn 1:1 for a
// comparison with the original's screenshots (`<path>-1080.png`), and plays it
// through the window pointer: a click on the window's body is taken and keeps
// the selection, the close box is taken and clears it, and Escape clears it as
// well. The house must show at least `min_people` figures. The camera and the
// selection are restored afterwards.
smoke_house_window :: proc(viewer: ^Viewer, index: int, path: string, min_people := 0) -> bool {
	if index < 0 || index >= len(viewer.map_view.mission_houses) { fmt.eprintfln("SMOKE GAME house window %s: no house", path); return false }
	camera_before := viewer.camera
	creature_before, house_before := viewer.selected_creature, viewer.selected_house
	defer {
		viewer.camera = camera_before
		viewer.selected_creature, viewer.selected_house = creature_before, house_before
	}
	centre := house_view_centre(viewer, index)
	viewer_centre_on_world(viewer, centre.x, centre.y)
	viewer_select_house(viewer, index)
	width, height := rl.GetScreenWidth(), rl.GetScreenHeight()
	smoke_capture_jobs(viewer, fmt.tprintf("%s.png", path), width, height, false, false)
	smoke_capture_jobs(viewer, fmt.tprintf("%s-1080.png", path), 1920, 1080, false, false)
	_, shown := viewer_house_window(viewer)

	jobs := &viewer.jobs
	house := viewer.map_view.mission_houses[index]
	kind := house_kind(viewer, index)
	panel := HOUSE_PANELS[kind]
	people := make([dynamic]int, context.temp_allocator)
	house_people(jobs.session.settlers[:], house_workplace(viewer, index), &people)
	labels := make([dynamic]u8, context.temp_allocator)
	for settler, i in people {
		if i > 0 { append(&labels, "; ") }
		append(&labels, house_person_label(jobs, settler))
		append(&labels, fmt.tprintf(" (%v)", jobs.session.settlers[settler].slot))
	}
	rows := make([dynamic]int, context.temp_allocator)
	if kind == .School { house_school_rows(jobs, house.player, &rows) }
	info := ""
	if kind == .Storage { info = fmt.tprintf(ingame_text(&jobs.gui, .Misc, TEXT_HOUSE_CAPACITY), storage_capacity(&viewer.map_view.house_set, house.house)) }

	scale := ingame_gui_scale(height)
	origin := house_window_origin(kind, width, height, scale)
	click :: proc(viewer: ^Viewer, point: rl.Vector2, width, height: i32) -> bool {
		return viewer_game_pointer(viewer, Game_Pointer{position = point, left_pressed = true, left_down = true}, width, height)
	}
	body_taken := click(viewer, origin + rl.Vector2{f32(panel.name_x + 2), f32(panel.name_y)} * f32(scale), width, height)
	body_kept := body_taken && viewer.selected_house == index
	buttons := house_window_buttons(kind, house.player == LOCAL_PLAYER, house_state(viewer, index))
	close := buttons.buttons[0]
	close_taken := click(viewer, origin + rl.Vector2{f32(close.x + close.w / 2), f32(close.y + close.h / 2)} * f32(scale), width, height)
	close_clears := close_taken && viewer.selected_house < 0 && viewer.selected_creature < 0
	viewer_select_house(viewer, index)
	escape_clears := viewer_jobs_take_escape(viewer) && viewer.selected_house < 0
	fmt.printfln("SMOKE GAME house window %s house=%d cell=%d,%d player=%d kind=%v name=%q info=%q frame=%d size=%dx%d shown=%v people=%d [%s] school rows=%d body click taken=%v selection kept=%v close taken=%v deselects=%v escape closes=%v",
		path, index, house.x, house.y, house.player, kind, house_display_name(viewer, index), info, panel.sprite, panel.width, panel.height, shown,
		len(people), string(labels[:]), len(rows), body_taken, body_kept, close_taken, close_clears, escape_clears)
	return shown && len(people) >= min_people && body_kept && close_clears && escape_clears && (kind != .School || len(rows) > 0) && (kind != .Storage || info != "")
}

// smoke_busy_house returns the local player's house of a window kind with the
// most people at work or study there, -1 when the player has none.
smoke_busy_house :: proc(viewer: ^Viewer, kind: House_Window_Kind) -> int {
	best, best_people := -1, -1
	for house, index in viewer.map_view.mission_houses {
		if house.player != LOCAL_PLAYER || house_kind(viewer, index) != kind { continue }
		people := 0
		if place := house_workplace(viewer, index); place >= 0 {
			people = viewer.jobs.session.workplaces[place].workers + viewer.jobs.session.workplaces[place].carriers
		}
		if people > best_people { best, best_people = index, people }
	}
	return best
}

// draw_house_gui draws the selected house's window over the mission.
draw_house_gui :: proc(viewer: ^Viewer, screen_width, screen_height: i32) {
	index, shown := viewer_house_window(viewer)
	if !shown || !ensure_ingame_gui(&viewer.jobs.gui, &viewer.assets) { return }
	draw_house_window(viewer, index, screen_width, screen_height)
}
