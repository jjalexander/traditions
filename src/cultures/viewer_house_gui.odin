package cultures

import "core:fmt"
import "core:math"
import "core:strings"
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
// - A construction site (house byte & 4) has a window of its own (mode 11),
//   not read; a site opens its type's window here with a progress line
//   (house_construction_text) and one line per material
//   (house_site_materials_text) [A].
//
// Every kind has the close box, a live view of the house, the house's name and
// a function bar; most add a box of figures, one per person holding a place in
// the house (people control 0x4483e9), and, the user's addition, a dwelling's
// residents family by family, each family on a block of its own and those
// living alone after them (house_people, house_figures). The player's storage
// adds its stock (below), a workshop its goods rows (0x44efe5: icon, name, units/capacity and
// "<" in or ">" out per Stock row; house_stock_display.md 3), the school its
// pupils and the trades it teaches. A click on a
// pupil's slot chooses him, and a click on a course has him study that trade.
//
// The player's storage (mode 7, 0x44f6f2; merchants_and_stores.md §3) shows
// "Capacity" as the goods held, since a store has no limit (the user's design,
// economy_storage.odin; the original prints its per-good Level x 100), up to
// five goods by descending demand with max(1, demand/4) "!" (0x44f7cd), the
// goods list with each good's count, a green marker when required > 0 and a
// red one when minimum > 0 (icons 0x89/0x8a, 0x449c4c), and for the selected
// good its count and its required and minimum, each with - / + (step 1, 10
// with Shift; commands 37-40). Where these sit is
// ours [A]: the original's positions for 50004-50007 and the list were not
// read, and goods are named by goods.cif names (the goods icon is GUI sprite
// 40 + Type, 0x435be9, but where this list would draw it was not read).
//
// Left out, because the session does not model what they show: the condition
// bar under the name (house +0x52 over a maximum by house level, 0x44f1a8; its
// row is kept empty), the dwelling's household
// goods icons (0x44f27e), Production with its - / + buttons (0x450862),
// "Required goods" of a workshop (0x450b47), the storage's trade page (0x44b14b
// toggle), the defence-mode icon and line (0x44f16c, 0x44f124), the
// trade window's offers (0x44faaf), the barracks' recruits (0x44ff38), and the
// people box's constructors and a storage's residents (0x448a21, 0x448aa2). Of the
// function bar Jump to house (a click on the live view does the same) and Burn
// house (Command_Demolish) are carried out; the defence, trade offers and
// online help buttons leave their slots empty.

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
	// Burn house (144, command 46): demolish (Command_Demolish).
	Burn,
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
	if local {
		// Online help (288) keeps the slot after the jump; Burn house follows.
		list.buttons[2] = House_Gui_Button{id = .Burn, sprite = 144, x = 15 + 20 * (slot + 2), y = panel.height - 30, w = 20, h = 20}
		list.count = 3
	}
	return
}

// Ingame_List is a listbox's rectangle (0x448c90). Rows are 12 pixels from its
// top; a list longer than the box is narrowed by 20 for the arrows. The trade
// list keeps a first shown row (TRADE_SCROLL_ROWS); the school list keeps the
// listbox's own pixel offset (ingame_list_scroll_offset).
Ingame_List :: struct {
	x, y, w, h: int,
}

ingame_list_visible_rows :: proc(list: Ingame_List) -> int { return list.h / INGAME_ROW }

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

// ingame_list_clamp_offset keeps a listbox's pixel offset (+0x80) in range as
// 0x4493bd does: 0 when the rows fit (total <= h, 0x4493a2), at most 0, and
// h - total - 1 once it reaches h - total.
ingame_list_clamp_offset :: proc(list: Ingame_List, offset, count: int) -> int {
	total := count * INGAME_ROW
	if total <= list.h || offset > 0 { return 0 }
	if offset <= list.h - total { return list.h - total - 1 }
	return offset
}

// ingame_list_row_at_offset is the row under a window point in a list drawn
// from a pixel offset, if a row is there inside the box.
ingame_list_row_at_offset :: proc(list: Ingame_List, origin: rl.Vector2, scale: i32, offset, count: int, pointer: rl.Vector2) -> (row: int, ok: bool) {
	if count <= 0 || !panel_hit(origin, scale, list.x, list.y, ingame_list_row_width(list, count), list.h, pointer) { return -1, false }
	y := int(math.floor((pointer.y - origin.y) / f32(scale))) - list.y - offset
	if y < 0 || y / INGAME_ROW >= count { return -1, false }
	return y / INGAME_ROW, true
}

// ingame_list_scroll_offset applies a wheel step or a click on an arrow to the
// pixel offset: h/3 pixels, up for a wheel step away from the user or the upper
// arrow (0x448dd4, 0x448e0f). It reports whether the pointer used either.
ingame_list_scroll_offset :: proc(list: Ingame_List, offset: ^int, count: int, origin: rl.Vector2, scale: i32, pointer: Game_Pointer) -> bool {
	if count * INGAME_ROW <= list.h || !panel_hit(origin, scale, list.x, list.y, list.w, list.h, pointer.position) { return false }
	step := list.h / 3
	if pointer.wheel != 0 {
		offset^ = ingame_list_clamp_offset(list, offset^ + (pointer.wheel > 0 ? step : -step), count)
		return true
	}
	if !pointer.left_pressed { return false }
	up, down := ingame_list_arrows(list)
	switch {
	case panel_hit(origin, scale, up[0] - 8, up[1] - 8, 16, 16, pointer.position): offset^ = ingame_list_clamp_offset(list, offset^ + step, count)
	case panel_hit(origin, scale, down[0] - 8, down[1] - 8, 16, 16, pointer.position): offset^ = ingame_list_clamp_offset(list, offset^ - step, count)
	case: return false
	}
	return true
}

// The school's course list (0x450955), its pupils' slots and the figures in
// them (0x44fce9): at most three pupils, the one clicked selected (0x44b711),
// else the first (0x451030).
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

// The storage window's own controls, placed by us [A] (TO_MEASURE.md): the
// goods list under the live view, the selected good's limit row and its
// required / minimum row under the list, above the people box (y 353).
STORAGE_LIST :: Ingame_List{22, 152, 256, 144}
STORAGE_GOOD_ROW_Y :: 300
STORAGE_POLICY_ROW_Y :: 316
// Marker icons of the goods list: green for required > 0 (0x89), red for
// minimum > 0 (0x8a) (0x449c4c, 0x449c7d).
STORAGE_MARK_REQUIRED :: 0x89
STORAGE_MARK_MINIMUM :: 0x8a
// "!" rows of the items required, right of the live view.
STORAGE_REQUIRED_Y :: 46

Storage_Button :: struct {
	sprite:     int,
	x, y, w, h: int,
}

// The - (141) and + (117) buttons, the settler window's bonus art.
STORAGE_BUTTONS := [Store_Command]Storage_Button{
	.Required_Down = {141, 106, STORAGE_POLICY_ROW_Y - 1, 14, 14},
	.Required_Up   = {117, 122, STORAGE_POLICY_ROW_Y - 1, 14, 14},
	.Minimum_Down  = {141, 236, STORAGE_POLICY_ROW_Y - 1, 14, 14},
	.Minimum_Up    = {117, 252, STORAGE_POLICY_ROW_Y - 1, 14, 14},
}

// storage_button_at is the storage window's - / + button under a window
// point.
storage_button_at :: proc(origin: rl.Vector2, scale: i32, pointer: rl.Vector2) -> (Store_Command, bool) {
	for button, command in STORAGE_BUTTONS {
		if panel_hit(origin, scale, button.x, button.y, button.w, button.h, pointer) { return command, true }
	}
	return .Required_Up, false
}

// storage_list_goods lists the goods a store takes that have a name in
// goods.cif (all 27 without a goods table), in their groups (GOOD_LIST_ORDER),
// each group under a heading row: a good row holds its Type, a heading row
// storage_heading_row(group) (negative, so never a good). A group with no good
// listed has no heading.
storage_list_goods :: proc(goods: ^Good_Set, has_goods: bool, rows: ^[dynamic]int) {
	clear(rows)
	heading_group := -1
	for good in GOOD_LIST_ORDER {
		if good >= STORAGE_GOOD_TYPES { continue }
		if has_goods && (good >= len(goods.by_type) || goods.by_type[good] < 0) { continue }
		if group := good_group(good); int(group) != heading_group {
			heading_group = int(group)
			append(rows, storage_heading_row(group))
		}
		append(rows, good)
	}
}

// storage_heading_row is the goods list's row value for a group's heading.
storage_heading_row :: proc(group: Good_Group) -> int { return -1 - int(group) }

// storage_row_heading is the group whose heading a goods list row is.
storage_row_heading :: proc(row: int) -> (group: Good_Group, ok: bool) {
	if row >= 0 || row < -len(Good_Group) { return .Building, false }
	return Good_Group(-1 - row), true
}

// storage_window_click applies a click on the storage window's list or
// buttons: a row selects its good, a button runs its command on the selected
// good with step 1 (10 with Shift). Reports whether the click hit either.
storage_window_click :: proc(window: ^House_Window, stock: ^House_Stock, rows: []int, origin: rl.Vector2, scale: i32, pointer: Game_Pointer) -> bool {
	hit, command, pressed := storage_window_hit(window, rows, origin, scale, pointer)
	if pressed && stock != nil { store_command(stock, command, window.good, store_step(pointer.shift)) }
	return hit
}

// storage_window_hit is the click's effect on the window itself: a row selects
// its good (a group heading selects nothing); `pressed` names the button hit, whose command the caller gives as
// a player's order (Command_Store_Policy).
storage_window_hit :: proc(window: ^House_Window, rows: []int, origin: rl.Vector2, scale: i32, pointer: Game_Pointer) -> (hit: bool, command: Store_Command, pressed: bool) {
	list := STORAGE_LIST
	window.offset = ingame_list_clamp_offset(list, window.offset, len(rows))
	if row, on_row := ingame_list_row_at_offset(list, origin, scale, window.offset, len(rows), pointer.position); on_row {
		if rows[row] >= 0 { window.good = rows[row] }
		return true, .Required_Up, false
	}
	if button, on_button := storage_button_at(origin, scale, pointer.position); on_button {
		return true, button, true
	}
	return panel_hit(origin, scale, list.x, list.y, list.w, list.h, pointer.position), .Required_Up, false
}

// house_store is the running economy's stock of a storage house, nil without
// one.
house_store :: proc(viewer: ^Viewer, index: int) -> ^House_Stock {
	ve := &viewer.jobs.economy
	workplace := house_workplace(viewer, index)
	if !ve.active || workplace < 0 || workplace >= len(ve.economy.stocks) || !ve.economy.stocks[workplace].storage { return nil }
	return &ve.economy.stocks[workplace]
}

// storage_capacity_text is the window's capacity line: text 329 with the goods
// held (a store has no limit to show); 0 without a running economy.
storage_capacity_text :: proc(viewer: ^Viewer, index: int) -> string {
	gui := &viewer.jobs.gui
	held := 0
	if stock := house_store(viewer, index); stock != nil { held = store_used(stock) }
	return fmt.tprintf(ingame_text(gui, .Misc, TEXT_HOUSE_CAPACITY), held)
}

// house_person_rank orders the figures (0x448995): workers before carriers,
// carriers before pupils (place flags 0x08, 0x40 and 0x20 rank 100, 200 and
// 300), and those who only stay at the house last, as the original's visitors
// (the house's own list, 1000).
house_person_rank :: proc(slot: Workplace_Slot) -> int {
	switch slot {
	case .Worker: return 100
	case .Carrier: return 200
	case .Student: return 300
	// Builders (role 0x10) work outside a site; they rank with the visitors [A].
	case .Visitor, .None, .Builder: return 1000
	}
	return 1000
}

// house_people lists the settlers at a workplace in the box's order. 0x448995
// fills the house's places 0..11 first, then a storage's residents (rank 0,
// 0x448aa2; the session gives homes in dwellings only, so there are none),
// then the visitors (0x448bd1), stopping at 50 (0x448a8f), and bubble-sorts the list by rank,
// which keeps the fill order among equals: by rank, then place, then settler.
// A dwelling's residents come family by family (home_family_order); `families`,
// when given, gets each family's run of the list, cut at the cap.
house_people :: proc(session: ^Job_Session, workplace: int, list: ^[dynamic]int, families: ^[dynamic]Family_Group = nil) {
	clear(list)
	if families != nil { clear(families) }
	if workplace < 0 { return }
	settlers := session.settlers[:]
	before :: proc(a, b: ^Job_Settler, a_index, b_index: int) -> bool {
		ra, rb := house_person_rank(a.slot), house_person_rank(b.slot)
		if ra != rb { return ra < rb }
		if a.place != b.place { return a.place < b.place }
		return a_index < b_index
	}
	for &settler, i in settlers {
		if settler.workplace != workplace || settler.slot == .Visitor || settler.slot == .None || len(list) >= HOUSE_PEOPLE_MAX { continue }
		append(list, i)
		for j := len(list) - 1; j > 0; j -= 1 {
			if !before(&settlers[list[j]], &settlers[list[j - 1]], list[j], list[j - 1]) { break }
			list[j], list[j - 1] = list[j - 1], list[j]
		}
	}
	// A dwelling's residents follow its places, wherever they are (the user's
	// rule: selecting a house shows who lives there), each family together and
	// those living alone after the families (the user's rule as well).
	residents := make([dynamic]int, context.temp_allocator)
	for &settler, i in settlers {
		if settler.has_home && settler.home == workplace && settler.workplace != workplace && !settler.dead { append(&residents, i) }
	}
	ordered := make([dynamic]int, context.temp_allocator)
	groups := make([dynamic]Family_Group, context.temp_allocator)
	home_family_order(session, residents[:], &ordered, &groups)
	base := len(list)
	for settler in ordered {
		if len(list) >= HOUSE_PEOPLE_MAX { break }
		append(list, settler)
	}
	if families != nil {
		for group in groups {
			first := base + group.first
			count := min(group.count, len(list) - first)
			if count >= 2 { append(families, Family_Group{first = first, count = count}) }
		}
	}
	for &settler, i in settlers {
		if len(list) >= HOUSE_PEOPLE_MAX { break }
		if settler.workplace == workplace && (settler.slot == .Visitor || settler.slot == .None) { append(list, i) }
	}
}

// house_school_pupil_slot is the slot of the pupil the school shows as chosen:
// the one clicked while he still studies there, else the first (0x451030),
// -1 without pupils.
house_school_pupil_slot :: proc(pupils: []int, selected: int, has_selected: bool) -> int {
	if len(pupils) == 0 { return -1 }
	if has_selected {
		for pupil, k in pupils { if pupil == selected { return k } }
	}
	return 0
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

// The people box keeps an empty place between a family and the figures next
// to it, and draws each family on a block of its own [O: the user wants a
// house's residents grouped by family; the original's box has no families].
HOUSE_FAMILY_FILL :: rl.Color{255, 236, 190, 44}
HOUSE_FAMILY_EDGE :: rl.Color{255, 236, 190, 120}
// A block reaches this far beyond its outer figures' feet, at most.
HOUSE_FAMILY_MARGIN :: 10

// house_family_gaps gives, for each of `count` figures, the empty places left
// of it: one before a family that does not open the box, one after a family
// that does not close it, a single one between two families.
house_family_gaps :: proc(count: int, families: []Family_Group, gaps: []int) {
	for &g in gaps[:count] { g = 0 }
	for family in families {
		if family.first > 0 && family.first < count { gaps[family.first] = 1 }
		next := family.first + family.count
		if next > 0 && next < count { gaps[next] = 1 }
	}
	for i in 1 ..< count { gaps[i] += gaps[i - 1] }
}

// house_family_step is the distance between neighbours in the box: as
// house_person_x, over the figures and `gaps` empty places.
house_family_step :: proc(count, width, gaps: int) -> f32 {
	slots := count - 1 + gaps
	if slots <= 0 { return 30 }
	return min(f32(width - 40) / f32(slots), 30)
}

// house_family_person_x is house_person_x with `gaps_before` of the box's
// `gaps` empty places left of the figure; without any it is house_person_x.
house_family_person_x :: proc(index, count, width, gaps_before, gaps: int) -> int {
	if gaps == 0 { return house_person_x(index, count, width) }
	step := house_family_step(count, width, gaps)
	x := f64(20)
	for _ in 0 ..< index + gaps_before { x += f64(step) }
	return int(x)
}

// house_family_block is a family's block in box pixels (x, width): from its
// first figure to its last, widened by a margin that keeps it clear of its
// neighbours, inside the box.
house_family_block :: proc(first_x, last_x, step, width: int) -> (x, w: int) {
	margin := clamp(step * 4 / 5, 2, HOUSE_FAMILY_MARGIN)
	left, right := max(first_x - margin, 1), min(last_x + margin, width - 1)
	return left, max(right - left, 0)
}

// House_Window keeps, for the house it was opened on, the school list's pixel
// offset (+0x80), the pupil clicked (+0x10a) and the course row clicked (+0x70,
// set at 0x448e54). The original clears that row on every rebuild of the rows
// (0x4492ec), which its school content routine runs whenever it draws with a
// house selected (0x44fd10); how that interleaves with the list's own draw was
// not traced. Here the row stays until another pupil is chosen.
House_Window :: struct {
	house:      int,
	offset:     int,
	pupil:      int,
	has_pupil:  bool,
	course:     int,
	has_course: bool,
	// The storage window's selected good (list 0x449ff9); its list scrolls with
	// `offset`.
	good:       int,
}

// viewer_house_window names the selected house when its window is shown: in a
// running session, outside the technology chart. The window is built anew for
// each selection (0x450615), so another house, or the same one after the
// selection cleared, starts afresh.
viewer_house_window :: proc(viewer: ^Viewer) -> (index: int, ok: bool) {
	jobs := &viewer.jobs
	if viewer.mode != .Game || !jobs.active || jobs.chart || viewer.loading { return -1, false }
	index = viewer.selected_house
	if index < 0 || index >= len(viewer.map_view.mission_houses) {
		jobs.house.house = -1
		return -1, false
	}
	if jobs.house.house != index { jobs.house = House_Window{house = index} }
	return index, true
}

// house_select_pupil chooses a pupil, or none; a change clears the course row.
house_select_pupil :: proc(window: ^House_Window, pupil: int, has_pupil: bool) {
	if window.has_pupil == has_pupil && (!has_pupil || window.pupil == pupil) { return }
	window.pupil, window.has_pupil = pupil, has_pupil
	window.has_course = false
}

house_state :: proc(viewer: ^Viewer, index: int) -> int {
	house := viewer.map_view.mission_houses[index]
	set := &viewer.map_view.house_set
	if house.house < 0 || house.house >= len(set.houses) { return 0 }
	return set.houses[house.house].state
}

// With every faction a computer player a storage opens its own-storage
// window, so its stock shows (viewer_sees_all).
house_kind :: proc(viewer: ^Viewer, index: int) -> House_Window_Kind {
	own := viewer.map_view.mission_houses[index].player == viewer_local_player(viewer)
	return house_window_kind(house_state(viewer, index), own || viewer_sees_all(viewer))
}

// house_construction_text is the site's steps and goods, or a damaged
// house's condition; "" for a house at full condition.
house_construction_text :: proc(viewer: ^Viewer, index: int) -> string {
	w := house_workplace(viewer, index)
	economy := &viewer.jobs.economy.economy
	if w < 0 || !viewer.jobs.economy.active || w >= len(economy.builds) { return "" }
	build := &economy.builds[w]
	if build.building { return fmt.tprintf("Building: step %d/%d, goods %d/%d", build.steps, build.build_time, build.goods_used, build.n) }
	if build.hp < build.max_hp { return fmt.tprintf("Condition %d/%d", build.hp, build.max_hp) }
	return ""
}

// house_workplace is the session's entry for a mission house; both come from
// the script's placements, so they are matched by cell.
house_workplace :: proc(viewer: ^Viewer, index: int) -> int {
	house := viewer.map_view.mission_houses[index]
	for &place, i in viewer.jobs.session.workplaces {
		// A house built on a fallen one's anchor: the standing pair matches.
		if place.x == house.x && place.y == house.y && place.destroyed == house.destroyed { return i }
	}
	return -1
}

WORK_AREA_FILL :: rl.Color{90, 170, 255, 30}
WORK_AREA_EDGE_FILL :: rl.Color{90, 170, 255, 120}
WORK_AREA_EDGE :: rl.Color{20, 60, 140, 220}
// What the men work at in the area (house_work_targets).
WORK_TARGET_FILL :: rl.Color{255, 210, 60, 120}
WORK_TARGET_EDGE :: rl.Color{190, 110, 0, 235}

// house_work_reach is how far the men of a house go out from its door for
// their work, in steps: the search radius of its first trade (JobWalkRange x
// 0.4; a fisherman's divided by the fishing divisor, a farmer's by the
// sowing one); 0 for a house whose men stay in or fetch from other houses
// (a workshop with inputs, a store, a home).
house_work_reach :: proc(viewer: ^Viewer, workplace: int) -> int {
	jobs := &viewer.jobs
	if !jobs.economy.active || workplace < 0 || workplace >= len(jobs.session.workplaces) { return 0 }
	economy := &jobs.economy.economy
	place := &jobs.session.workplaces[workplace]
	if place.building || place.house < 0 || place.house >= len(jobs.session.book.houses) { return 0 }
	if workplace < len(economy.stocks) {
		stock := &economy.stocks[workplace]
		if stock.incoming != {} || stock.outgoing == {} { return 0 }
	}
	for job in jobs.session.book.houses[place.house].inhabitants {
		timing := job_timing(economy, job)
		trades := &economy.config.trades
		switch {
		case job == 13 || job == 54: return job_search_steps(timing, trades.fish_search_divisor)
		case job_is_farmer(job): return job_search_steps(timing, trades.sow_search_divisor)
		case job == 12 || job == 56: return job_search_steps(timing, trades.hunt_search_divisor)
		case: return timing.search_steps
		}
	}
	return 0
}

// draw_selected_work_area shades the cells the selected house's men work
// within, round its door, rims its edge [O: the user wants the working area
// shown when a building is selected], and marks what they work at in it.
draw_selected_work_area :: proc(viewer: ^Viewer, camera: ^Map_Camera) {
	if viewer.mode != .Game || !viewer.jobs.active || !viewer.jobs.economy.active { return }
	index := viewer.selected_house
	if index < 0 || index >= len(viewer.map_view.mission_houses) { return }
	w := house_workplace(viewer, index)
	r := house_work_reach(viewer, w)
	if r <= 0 { return }
	economy := &viewer.jobs.economy.economy
	door := [2]int{viewer.jobs.session.workplaces[w].x, viewer.jobs.session.workplaces[w].y}
	if w < len(economy.doors) { door = economy.doors[w] }
	view := &viewer.map_view
	// The walked area (economy_work_area.odin): what blocks the way cuts it;
	// a woodcutter's takes in the settlement it touches (house_work_area).
	session := &viewer.jobs.session
	area := house_work_area(economy, session, &view.house_set, w, door[0], door[1], r)
	x0, y0, x1, y1 := door[0] - r, door[1] - r, door[0] + r, door[1] + r
	if area.joined != nil {
		x0, y0 = min(x0, area.join_x), min(y0, area.join_y)
		x1, y1 = max(x1, area.join_x + area.join_w - 1), max(y1, area.join_y + area.join_h - 1)
	}
	for y in y0 ..= y1 {
		for x in x0 ..= x1 {
			if !work_area_has(&area, x, y) { continue }
			// Its edge: a cell with a neighbour outside the area.
			edge := false
			for direction in 0 ..< 6 {
				nx, ny := hex_step(x, y, direction)
				if !work_area_has(&area, nx, ny) { edge = true; break }
			}
			if edge {
				draw_build_grid_tile(view, camera, x, y, WORK_AREA_EDGE_FILL, WORK_AREA_EDGE)
			} else {
				centre, corners := map_ground_tile(view, camera, x, y)
				points: [8]rl.Vector2
				points[0] = centre
				for corner, i in corners { points[i + 1] = corner }
				points[7] = points[1]
				rl.DrawTriangleFan(&points[0], 8, WORK_AREA_FILL)
			}
		}
	}
	// What its men work at in the area, by their trade (the resources in
	// range) [O: the user wants them highlighted when a building is selected].
	for c in house_work_targets(economy, session, w, r, &view.house_set) {
		draw_build_grid_tile(view, camera, c[0], c[1], WORK_TARGET_FILL, WORK_TARGET_EDGE)
	}
}

// house_display_name is the type's NameText row of ongame_houses (0x404220).
house_display_name :: proc(viewer: ^Viewer, index: int) -> string {
	jobs := &viewer.jobs
	house := viewer.map_view.mission_houses[index]
	set := &viewer.map_view.house_set
	if house.house < 0 || house.house >= len(set.houses) { return "?" }
	if name, found := house_jobs_display_name(jobs, house.house); found { return name }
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

// The hover text's roles (0x448738-0x44893d): Worker (place flag 0x08),
// Constructor (0x10), Trainee (0x20), Carrier (0x40); Visitor without flags.
TEXT_HOUSE_WORKER :: 389
TEXT_HOUSE_CONSTRUCTOR :: 390
TEXT_HOUSE_TRAINEE :: 391
TEXT_HOUSE_CARRIER :: 392
TEXT_HOUSE_VISITOR :: 394
// A resident's role in 0x448686's list, " %s %d" with his home's number:
// "lives in home number" [O: row 393 of ongame_misc_eng.sal read through the
// engine; the user saw the original label residents so;
// docs/research/interface/house_window_hover_labels.md].
TEXT_HOUSE_RESIDENT :: 393
// A married resident's home number is followed by the rings glyph, '$' (font
// slot 0x04, docs/research/interface/settler_window_completeness_review.md)
// after a space; residents only, not a married visitor or worker [O: the user
// saw the married sign so in the original].
HOUSE_MARRIED_SIGN :: "$"

// house_home_number is the home a resident of the dwelling at `workplace`
// lives in, counted from 1 in the people box's order: one home per family of
// home_family_order and one per resident living alone, as home_families counts
// the families that fill a dwelling's homes (0x418931). 0 for someone who does
// not live there. [O: the user saw the original number homes so;
// docs/research/interface/house_window_hover_labels.md]
house_home_number :: proc(session: ^Job_Session, workplace, settler: int) -> int {
	if workplace < 0 || settler < 0 || settler >= len(session.settlers) { return 0 }
	entry := &session.settlers[settler]
	if entry.dead || !entry.has_home || entry.home != workplace { return 0 }
	residents := make([dynamic]int, context.temp_allocator)
	for &other, i in session.settlers {
		if !other.dead && other.has_home && other.home == workplace { append(&residents, i) }
	}
	ordered := make([dynamic]int, context.temp_allocator)
	groups := make([dynamic]Family_Group, context.temp_allocator)
	home_family_order(session, residents[:], &ordered, &groups)
	number, k, g := 0, 0, 0
	for k < len(ordered) {
		number += 1
		run := 1
		if g < len(groups) && groups[g].first == k {
			run = groups[g].count
			g += 1
		}
		for person in ordered[k:k + run] { if person == settler { return number } }
		k += run
	}
	return 0
}

// house_person_label is a figure's hover text (0x448686) in the window of the
// house at `workplace`: the name; for a man ", ", his trade and "  " (0x4b2bd0,
// 0x4b1e6c); then " (" and ")" (0x4b1268, 0x4b126c) around the roles, each
// after a space (0x4b0a68): his place's role when he holds one in this house,
// then "lives in home number N" when he lives here (house_home_number), and
// the rings glyph when he is married (HOUSE_MARRIED_SIGN); around
// Visitor when he has neither. A site's builder (role 0x10) is a Constructor
// [O: the user checked these labels in the original].
house_person_label :: proc(jobs: ^Job_View, settler: int, workplace: int) -> string {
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
	if class == .Man || class == .Soldier { name = fmt.tprintf("%s, %s  ", name, job_raw_name(jobs, entry.jobs.job)) }
	roles := ""
	if entry.workplace == workplace {
		role := -1
		switch entry.slot {
		case .Worker: role = TEXT_HOUSE_WORKER
		case .Student: role = TEXT_HOUSE_TRAINEE
		case .Carrier: role = TEXT_HOUSE_CARRIER
		case .Builder: role = TEXT_HOUSE_CONSTRUCTOR
		case .Visitor, .None:
		}
		if role >= 0 { roles = fmt.tprintf(" %s", ingame_text(&jobs.gui, .Misc, role)) }
	}
	if home := house_home_number(&jobs.session, workplace, settler); home > 0 {
		roles = fmt.tprintf("%s %s %d", roles, ingame_text(&jobs.gui, .Misc, TEXT_HOUSE_RESIDENT), home)
		if entry.has_partner { roles = fmt.tprintf("%s %s", roles, HOUSE_MARRIED_SIGN) }
	}
	if roles == "" { return fmt.tprintf("%s (%s)", name, ingame_text(&jobs.gui, .Misc, TEXT_HOUSE_VISITOR)) }
	return fmt.tprintf("%s (%s)", name, roles)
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
	palette, _ := creature_palette(view, &viewer.assets, draw_index)
	// The figures are indexed sprites drawn in the GUI layer, outside the world
	// pass: the palette shader ends with them.
	defer indexed_sprites_end()
	draw_lit_sprite(view, &view.textures[body], point, zoom, brightness, palette)
	draw := view.mission_creature_draws[draw_index]
	if draw.head == OVERLAY_NONE && draw.cap == OVERLAY_NONE && draw.job_hat == OVERLAY_NONE { return }
	if head, head_ok := creature_overlay_texture(view, &viewer.assets, draw_index, draw.frame, MAP_LAYER_HEAD); head_ok {
		draw_lit_sprite(view, &view.textures[head], point, zoom, brightness, palette)
	}
	if cap, cap_ok := creature_overlay_texture(view, &viewer.assets, draw_index, draw.frame, MAP_LAYER_CAP); cap_ok {
		draw_lit_sprite(view, &view.textures[cap], point, zoom, brightness, palette)
	}
}

// house_figure_covers reports whether a drawn layer of the figure, body, head
// or cap, has an opaque pixel under the point: 0x4485c5 runs the sprite pixel
// test 0x487bf0 on the body and then the second bob. Layers not drawn are not
// tested, as in mission_creature_at.
@(private = "file")
house_figure_covers :: proc(viewer: ^Viewer, settler: int, point: rl.Vector2, scale: i32, pointer: rl.Vector2) -> bool {
	view := &viewer.map_view
	assets := &viewer.assets
	draw_index, body, ok := house_figure_texture(viewer, settler)
	if !ok { return false }
	draw := &view.mission_creature_draws[draw_index]
	zoom := f32(scale)
	covers :: proc(view: ^Map_View, assets: ^Render_Assets, library_name: string, frame: int, point: rl.Vector2, zoom: f32, pointer: rl.Vector2) -> bool {
		library_index, found, decode_error := map_find_animation_library(view, assets, library_name)
		if decode_error != .None || !found { return false }
		sprite, sprite_ok := bmd_bob(&assets.animation_libraries[library_index].library, frame)
		return sprite_ok && sprite_covers_layer_point(sprite, point, zoom, pointer)
	}
	if rl.CheckCollisionPointRec(pointer, mission_creature_rect(&view.textures[body], point, zoom)) {
		if covers(view, assets, view.animations.animations[draw.animation].bob_library, draw.frame, point, zoom, pointer) { return true }
	}
	for layer in ([2]u8{MAP_LAYER_HEAD, MAP_LAYER_CAP}) {
		texture, drawn := creature_overlay_texture(view, assets, draw_index, draw.frame, layer)
		if !drawn || !rl.CheckCollisionPointRec(pointer, mission_creature_rect(&view.textures[texture], point, zoom)) { continue }
		overlay, head, bob, overlay_ok := creature_overlay_source(view, assets, draw, draw.frame, layer)
		if overlay_ok && covers(view, assets, overlay_library_name(head, overlay), bob, point, zoom, pointer) { return true }
	}
	return false
}

// house_figure_at is the people box's figure under a window point, the last
// drawn first (0x4485c5 tests from the last entry). The box is a child control
// whose figures are drawn clipped to it, so it only answers inside its rect.
@(private = "file")
house_figure_at :: proc(viewer: ^Viewer, panel: House_Panel, origin: rl.Vector2, settlers: []int, points: []rl.Vector2, scale: i32, pointer: rl.Vector2) -> (settler: int, ok: bool) {
	box := panel.people
	if !panel.has_people || !panel_hit(origin, scale, box[0], box[1], box[2], box[3], pointer) { return -1, false }
	for i := len(settlers) - 1; i >= 0; i -= 1 {
		if house_figure_covers(viewer, settlers[i], points[i], scale, pointer) { return settlers[i], true }
	}
	return -1, false
}

// House_Figures are the figures a window shows: the people box's, then the
// school's pupils, with their window points, and the people box's family
// blocks (box x and width of each).
@(private = "file")
House_Figures :: struct {
	settlers: [dynamic]int,
	points:   [dynamic]rl.Vector2,
	blocks:   [dynamic][2]int,
}

@(private = "file")
house_figures :: proc(viewer: ^Viewer, index: int, origin: rl.Vector2, scale: i32, allocator := context.temp_allocator) -> (figures: House_Figures, people: [dynamic]int) {
	figures.settlers = make([dynamic]int, allocator)
	figures.points = make([dynamic]rl.Vector2, allocator)
	figures.blocks = make([dynamic][2]int, allocator)
	people = make([dynamic]int, allocator)
	families := make([dynamic]Family_Group, allocator)
	session := &viewer.jobs.session
	settlers := session.settlers[:]
	house_people(session, house_workplace(viewer, index), &people, &families)
	panel := HOUSE_PANELS[house_kind(viewer, index)]
	if panel.has_people {
		box := panel.people
		count := len(people)
		gaps := make([]int, count, allocator)
		house_family_gaps(count, families[:], gaps)
		total := count > 0 ? gaps[count - 1] : 0
		xs := make([]int, count, allocator)
		for settler, i in people {
			xs[i] = house_family_person_x(i, count, box[2], gaps[i], total)
			append(&figures.settlers, settler)
			append(&figures.points, house_figure_point(origin, scale, box[0] + xs[i], box[1] + box[3] - 15))
		}
		step := int(house_family_step(count, box[2], total))
		for family in families {
			x, w := house_family_block(xs[family.first], xs[family.first + family.count - 1], step, box[2])
			append(&figures.blocks, [2]int{x, w})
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
	rows := make([dynamic]int, context.temp_allocator)
	if kind == .School {
		house_school_rows(jobs, house.player, &rows)
		if ingame_list_scroll_offset(HOUSE_SCHOOL_LIST, &jobs.house.offset, len(rows), origin, scale, pointer) { return true }
	}
	if kind == .Storage {
		storage_list_goods(&jobs.economy.goods, jobs.economy.has_goods, &rows)
		if ingame_list_scroll_offset(STORAGE_LIST, &jobs.house.offset, len(rows), origin, scale, pointer) { return true }
		if pointer.left_pressed {
			store := house_store(viewer, index)
			hit, command, pressed := storage_window_hit(&jobs.house, rows[:], origin, scale, pointer)
			if pressed && store != nil {
				_, _ = viewer_player_command(viewer, viewer_local_player(viewer), Command_Store_Policy{workplace = house_workplace(viewer, index), good = jobs.house.good, command = command, step = store_step(pointer.shift)})
			}
			if hit { return true }
		}
	}
	if !pointer.left_pressed { return true }
	// The player's barracks: its recruits and their rows (viewer_barracks_gui.odin).
	if kind == .Barracks && house.player == viewer_local_player(viewer) && barracks_gui_pointer(viewer, house_workplace(viewer, index), origin, scale, position) { return true }
	figures, people := house_figures(viewer, index, origin, scale)
	if kind == .School {
		// A click on a course row outlines it (+0x70, 0x448e3a) and has the
		// chosen pupil study that trade (command 0x22, 0x44b377), as the settler
		// window's school list does (job_session_enroll).
		list := HOUSE_SCHOOL_LIST
		jobs.house.offset = ingame_list_clamp_offset(list, jobs.house.offset, len(rows))
		if row, on_row := ingame_list_row_at_offset(list, origin, scale, jobs.house.offset, len(rows), position); on_row {
			jobs.house.course, jobs.house.has_course = rows[row], true
			pupils, pupil_count := house_pupils(jobs.session.settlers[:], people[:])
			if k := house_school_pupil_slot(pupils[:pupil_count], jobs.house.pupil, jobs.house.has_pupil); k >= 0 {
				trainee, known := job_trainee(&jobs.session.book, rows[row])
				ok, reason := false, Command_Refusal.Cannot_Study
				if known { ok, reason = viewer_player_command(viewer, viewer_local_player(viewer), Command_Enroll{settler = pupils[k], school = house_workplace(viewer, index), trainee = trainee}) }
				if ok { job_notice(jobs, "Studies %s at school", job_name(jobs, trainee)) } else { job_notice(jobs, "Cannot study: %v", reason) }
			}
			return true
		}
		if panel_hit(origin, scale, list.x, list.y, list.w, list.h, position) { return true }
	}
	list := house_window_buttons(kind, house.player == viewer_local_player(viewer), house_state(viewer, index))
	for button in list.buttons[:list.count] {
		if !panel_hit(origin, scale, button.x, button.y, button.w, button.h, position) { continue }
		switch button.id {
		case .Close: viewer_select_house(viewer, -1)
		case .Jump_To_House:
			centre := house_view_centre(viewer, index)
			viewer_centre_on_world(viewer, centre.x, centre.y)
		case .Burn:
			name := house_display_name(viewer, index)
			ok, reason := viewer_player_command(viewer, viewer_local_player(viewer), Command_Demolish{workplace = house_workplace(viewer, index)})
			if ok {
				viewer_select_house(viewer, -1)
				job_notice(jobs, "%s was demolished", name)
			} else {
				job_notice(jobs, "Cannot demolish: %v", reason)
			}
		}
		return true
	}
	// A click on the live view jumps to the house as well (control 0xc358).
	if panel_hit(origin, scale, panel.view[0], panel.view[1], panel.view[2], panel.view[3], position) {
		centre := house_view_centre(viewer, index)
		viewer_centre_on_world(viewer, centre.x, centre.y)
		return true
	}
	// A click on one of the player's people in the box selects him (0x44b503)
	// and, the user's addition, centres the camera on him; watching computer
	// players, anyone's people (viewer_sees_all).
	box_count := panel.has_people ? len(people) : 0
	if settler, on_figure := house_figure_at(viewer, panel, origin, figures.settlers[:box_count], figures.points[:box_count], scale, position); on_figure {
		if jobs.session.settlers[settler].player == viewer_local_player(viewer) || viewer_sees_all(viewer) {
			house_select_person(viewer, settler)
		}
		return true
	}
	box := panel.people
	if panel.has_people && panel_hit(origin, scale, box[0], box[1], box[2], box[3], position) { return true }
	// A click elsewhere on the school chooses the pupil whose slot it hits, or
	// none, which shows the first again (0x44b711-0x44b741, 0x450e5e).
	if kind == .School {
		pupils, pupil_count := house_pupils(jobs.session.settlers[:], people[:])
		slot := house_school_slot_at(origin, scale, pupil_count, position)
		house_select_pupil(&jobs.house, slot >= 0 ? pupils[max(slot, 0)] : -1, slot >= 0)
	}
	return true
}

// house_school_slot_at is the pupil slot under a window point (0x450e5e), -1
// for none.
@(private = "file")
house_school_slot_at :: proc(origin: rl.Vector2, scale: i32, count: int, pointer: rl.Vector2) -> int {
	slot := HOUSE_SCHOOL_SLOT
	for k in 0 ..< count {
		if panel_hit(origin, scale, slot[0], slot[1] + HOUSE_SCHOOL_SLOT_STEP * k, slot[2], slot[3], pointer) { return k }
	}
	return -1
}

// prepare_house_gui renders the selected house's live view and readies its
// figures' textures, outside any other target.
prepare_house_gui :: proc(viewer: ^Viewer, time: f64) {
	index, shown := viewer_house_window(viewer)
	if !shown || !job_gui_ready(viewer) { return }
	panel := HOUSE_PANELS[house_kind(viewer, index)]
	render_mini_view(viewer, i32(panel.view[2] - 2), i32(panel.view[3] - 2), house_view_centre(viewer, index), time)
	people := make([dynamic]int, context.temp_allocator)
	house_people(&viewer.jobs.session, house_workplace(viewer, index), &people)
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
		// 0x451fc1) with "Capacity": the goods held, since a store has no limit
		// (0x44f77d prints the original's per-good capacity).
		if kind == .Storage {
			lines.y += INGAME_ROW
			draw_ingame_line(gui, origin, scale, &lines, storage_capacity_text(viewer, index))
		}
		// A building site's progress, or a house's condition (construction;
		// the site window, mode 11, and the condition bar are not read, so
		// these lines are ours [A]).
		if text := house_construction_text(viewer, index); text != "" {
			lines.y += INGAME_ROW
			draw_ingame_line(gui, origin, scale, &lines, text)
		}
		// A site's materials, one line a good.
		materials := make([dynamic]string, context.temp_allocator)
		house_site_materials_text(viewer, index, &materials)
		for text in materials {
			lines.y += INGAME_ROW
			draw_ingame_line(gui, origin, scale, &lines, text)
		}
		// A workshop's goods rows follow the condition bar's row (0x44f5d5).
		if kind == .Workshop || kind == .Other {
			lines.y += INGAME_ROW
			draw_house_stock_rows(viewer, index, origin, scale, &lines)
		} else if kind != .Storage && viewer_sees_all(viewer) {
			// Watching computer players: a dwelling's pantry, a school's or
			// a barracks' goods, one line per good held [A].
			lines.y += INGAME_ROW
			draw_house_held_goods(viewer, index, origin, scale, &lines)
		}
	} else {
		_ = draw_ingame_text(gui, .Small, .White, origin, panel.name_x, panel.name_y, name, scale)
	}
	if kind == .Storage { draw_storage_stock(viewer, index, origin, scale) }
	if kind == .Barracks && house.player == viewer_local_player(viewer) { draw_barracks_section(viewer, house_workplace(viewer, index), origin, scale) }

	figures, people := house_figures(viewer, index, origin, scale)
	session := &jobs.session
	chosen := -1
	if kind == .School {
		pupils, pupil_count := house_pupils(session.settlers[:], people[:])
		chosen = house_school_pupil_slot(pupils[:pupil_count], jobs.house.pupil, jobs.house.has_pupil)
		// Pupil slots: the one under the pointer outlined grey, the chosen one
		// white, then each pupil's study bar (0x44fd88-0x44feea).
		for k in 0 ..< pupil_count {
			slot := HOUSE_SCHOOL_SLOT
			y := slot[1] + HOUSE_SCHOOL_SLOT_STEP * k
			if panel_hit(origin, scale, slot[0], y, slot[2], slot[3], pointer) { draw_ingame_outline(origin, slot[0], y, slot[2], slot[3], scale, gui.palette[INGAME_HOVER_OUTLINE_INDEX]) }
			if k == chosen { draw_ingame_outline(origin, slot[0], y, slot[2], slot[3], scale, gui.palette[INGAME_SELECTED_OUTLINE_INDEX]) }
			entry := &session.settlers[pupils[k]]
			if entry.jobs.studying {
				bar := HOUSE_SCHOOL_BAR
				draw_ingame_bar(gui, origin, bar[0], bar[1] + HOUSE_SCHOOL_SLOT_STEP * k, bar[2], bar[3], study_percent(&entry.jobs), scale)
			}
		}

		// The course list: crowned master names, gold where the chosen pupil may
		// learn the trade (row flag, style 4), white otherwise (0x448fe8). Rows
		// sit at the pixel offset, clipped to the box (0x448ed6); the row under
		// the pointer is outlined grey, the one clicked white (0x448f32).
		rows := make([dynamic]int, context.temp_allocator)
		house_school_rows(jobs, house.player, &rows)
		list := HOUSE_SCHOOL_LIST
		count := len(rows)
		jobs.house.offset = ingame_list_clamp_offset(list, jobs.house.offset, count)
		width := ingame_list_row_width(list, count)
		hovered, on_row := ingame_list_row_at_offset(list, origin, scale, jobs.house.offset, count, pointer)
		tribe := &session.tribes[clamp(house.player, 0, MAX_JOB_PLAYERS - 1)]
		rl.BeginScissorMode(i32(origin.x + f32(list.x) * s), i32(origin.y + f32(list.y) * s), i32(f32(width) * s), i32(f32(list.h) * s))
		for master, row in rows {
			y := list.y + jobs.house.offset + row * INGAME_ROW
			if y + INGAME_ROW <= list.y || y >= list.y + list.h { continue }
			gold := false
			if chosen >= 0 {
				if trainee, ok := job_trainee(&session.book, master); ok { gold = school_teaches(&session.book, tribe, &session.settlers[pupils[chosen]].jobs, trainee) }
			}
			_ = draw_ingame_text(gui, .Small, gold ? .Gold : .White, origin, list.x + 3, y + 1, job_raw_name(jobs, master), scale)
			if on_row && row == hovered { draw_ingame_outline(origin, list.x, y, width, INGAME_ROW, scale, gui.palette[INGAME_HOVER_OUTLINE_INDEX]) }
			if jobs.house.has_course && master == jobs.house.course { draw_ingame_outline(origin, list.x, y, width, INGAME_ROW, scale, gui.palette[INGAME_SELECTED_OUTLINE_INDEX]) }
		}
		rl.EndScissorMode()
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
	// (0x448537); then the pupils in their slots, the chosen one lit (0x44fef6).
	box_count := panel.has_people ? len(people) : 0
	hovered, on_figure := house_figure_at(viewer, panel, origin, figures.settlers[:box_count], figures.points[:box_count], scale, pointer)
	if box_count > 0 {
		box := panel.people
		rl.BeginScissorMode(i32(origin.x + f32(box[0]) * s), i32(origin.y + f32(box[1]) * s), i32(f32(box[2]) * s), i32(f32(box[3]) * s))
		// Each family's block behind its figures, over the box's height.
		for block in figures.blocks {
			rect := rl.Rectangle{origin.x + f32(box[0] + block[0]) * s, origin.y + f32(box[1] + 2) * s, f32(block[1]) * s, f32(box[3] - 4) * s}
			rl.DrawRectangleRec(rect, HOUSE_FAMILY_FILL)
			rl.DrawRectangleLinesEx(rect, s, HOUSE_FAMILY_EDGE)
		}
		for i in 0 ..< box_count { draw_house_figure(viewer, figures.settlers[i], figures.points[i], scale, on_figure && figures.settlers[i] == hovered) }
		rl.EndScissorMode()
	}
	for i in box_count ..< len(figures.settlers) { draw_house_figure(viewer, figures.settlers[i], figures.points[i], scale, i - box_count == chosen) }

	list := house_window_buttons(kind, house.player == viewer_local_player(viewer), house_state(viewer, index))
	for button in list.buttons[:list.count] {
		state := button_state(jobs, panel_hit(origin, scale, button.x, button.y, button.w, button.h, pointer))
		draw_ingame_button(gui, assets, button.sprite, origin, button.x, button.y, button.w, button.h, scale, .Small, state)
	}

	// The hover text of the box's figure under the pointer, the people
	// control's (0x448686). Hover is limited to the box, so the pupils the
	// window draws in their slots (0x44fef6) get none here.
	if on_figure { draw_ingame_tooltip(gui, house_person_label(jobs, hovered, house_workplace(viewer, index)), pointer, screen_width, screen_height, scale) }
}

// The workshop goods rows (0x44efe5, house_stock_display.md 3): 6 px below the
// line, one row of INGAME_ROW per Stock row, the good's icon (GUI sprite 40 +
// good, 0x435be9) at x, y + 5, its name at x + 10, units/capacity ending at x +
// 118 and "<" (incoming) or ">" (outgoing) at x + 128.
HOUSE_STOCK_ROWS_GAP :: 6
HOUSE_GOOD_ICON_BASE :: 40
HOUSE_STOCK_NAME_X :: 10
HOUSE_STOCK_AMOUNT_RIGHT :: 118
HOUSE_STOCK_DIRECTION_X :: 128

// draw_house_stock_rows draws a workshop's goods rows from the economy's stock
// (0 without one) and its type's row capacities.
draw_house_stock_rows :: proc(viewer: ^Viewer, index: int, origin: rl.Vector2, scale: i32, lines: ^Ingame_Lines) {
	jobs := &viewer.jobs
	gui := &jobs.gui
	house := viewer.map_view.mission_houses[index]
	set := &viewer.map_view.house_set
	if house.house < 0 || house.house >= len(set.houses) { return }
	definition := &set.houses[house.house]
	workplace := house_workplace(viewer, index)
	x := lines.left
	lines.y += HOUSE_STOCK_ROWS_GAP
	for row in definition.stocks[:definition.stock_count] {
		units, _, _ := economy_house_units(viewer, workplace, row.good)
		y := lines.y
		draw_ingame_sprite(gui, &viewer.assets, HOUSE_GOOD_ICON_BASE + row.good, origin, x, y + 5, scale)
		name := jobs.economy.has_goods ? good_name(&jobs.economy.goods, row.good) : "?"
		_ = draw_ingame_text(gui, .Small, .White, origin, x + HOUSE_STOCK_NAME_X, y, name, scale)
		amount := fmt.tprintf("%d/%d", units, row.capacity)
		_ = draw_ingame_text(gui, .Small, .White, origin, x + HOUSE_STOCK_AMOUNT_RIGHT - ingame_text_width(gui, .Small, amount), y, amount, scale)
		_ = draw_ingame_text(gui, .Small, .White, origin, x + HOUSE_STOCK_DIRECTION_X, y, row.incoming ? "<" : ">", scale)
		lines.y += INGAME_ROW
	}
}

// house_select_person selects a settler from a house window's people box and
// centres the camera on him (inside, he stands at the house). False when he
// has no draw.
house_select_person :: proc(viewer: ^Viewer, settler: int) -> bool {
	draw := settler_draw_index(viewer, settler)
	if draw < 0 { return false }
	viewer_select_creature(viewer, draw)
	world_x, world_y := creature_world_position(&viewer.map_view, viewer.map_view.mission_creature_draws[draw])
	viewer_centre_on_world(viewer, world_x, world_y)
	return true
}

// house_held_goods_text is "name: units" for each good the house holds, in
// good order; empty without the economy.
house_held_goods_text :: proc(viewer: ^Viewer, index: int, out: ^[dynamic]string) {
	jobs := &viewer.jobs
	workplace := house_workplace(viewer, index)
	for good in 0 ..< GOOD_TYPES {
		units, _, ok := economy_house_units(viewer, workplace, good)
		if !ok { return }
		if units <= 0 { continue }
		name := jobs.economy.has_goods ? good_name(&jobs.economy.goods, good) : "?"
		append(out, fmt.tprintf("%s: %d", name, units))
	}
}

// house_site_materials_text lists a building site's materials, one line per
// good its ConstructionSet takes: arrived (built in or lying there) of
// needed, and how many lie there not yet built in, as "Wood: 2/3 (1 here)"
// (our lines: the original's site window, mode 11, is not read [A]).
house_site_materials_text :: proc(viewer: ^Viewer, index: int, out: ^[dynamic]string) {
	jobs := &viewer.jobs
	w := house_workplace(viewer, index)
	economy := &jobs.economy.economy
	if w < 0 || !jobs.economy.active || w >= len(economy.builds) || !economy.builds[w].building { return }
	build := &economy.builds[w]
	for good, slot in CONSTRUCTION_SLOT_GOODS {
		if build.needed[slot] <= 0 { continue }
		name := jobs.economy.has_goods ? good_name(&jobs.economy.goods, good) : "?"
		append(out, site_material_line(name, build.used[slot], build.delivered[slot], build.needed[slot]))
	}
}

// site_material_line is one material's line: arrived of needed, and how
// many lie at the site when any do.
site_material_line :: proc(name: string, used, delivered, needed: int) -> string {
	if delivered > 0 { return fmt.tprintf("%s: %d/%d (%d here)", name, used + delivered, needed, delivered) }
	return fmt.tprintf("%s: %d/%d", name, used + delivered, needed)
}

// draw_house_held_goods draws house_held_goods_text as info lines, or
// "Empty" when it holds nothing.
draw_house_held_goods :: proc(viewer: ^Viewer, index: int, origin: rl.Vector2, scale: i32, lines: ^Ingame_Lines) {
	gui := &viewer.jobs.gui
	held := make([dynamic]string, context.temp_allocator)
	house_held_goods_text(viewer, index, &held)
	if len(held) == 0 {
		draw_ingame_line(gui, origin, scale, lines, "Empty")
		return
	}
	for text in held {
		draw_ingame_line(gui, origin, scale, lines, text)
		lines.y += INGAME_ROW
	}
}

// draw_storage_stock draws the player's storage's stock: the items required
// right of the live view, the goods list, and the selected good's limit,
// required and minimum with their - / + buttons.
draw_storage_stock :: proc(viewer: ^Viewer, index: int, origin: rl.Vector2, scale: i32) {
	jobs := &viewer.jobs
	gui := &jobs.gui
	assets := &viewer.assets
	ve := &jobs.economy
	stock := house_store(viewer, index)
	if stock == nil { return }
	pointer := jobs.last_pointer
	s := f32(scale)
	panel := HOUSE_PANELS[House_Window_Kind.Storage]

	// Items required: demand only, never a required amount alone (0x44f7cd).
	goods, marks, count := store_items_required(stock)
	for k in 0 ..< count {
		bangs := "!!!!!"
		text := fmt.tprintf("%s %s", good_name(&ve.goods, goods[k]), bangs[:clamp(marks[k], 1, 5)])
		_ = draw_ingame_text(gui, .Small, .White, origin, panel.name_x, STORAGE_REQUIRED_Y + k * INGAME_ROW, text, scale)
	}

	// The goods list, clipped to its box; the selected row outlined white, the
	// one under the pointer grey.
	rows := make([dynamic]int, context.temp_allocator)
	storage_list_goods(&ve.goods, ve.has_goods, &rows)
	list := STORAGE_LIST
	jobs.house.offset = ingame_list_clamp_offset(list, jobs.house.offset, len(rows))
	width := ingame_list_row_width(list, len(rows))
	hovered, on_row := ingame_list_row_at_offset(list, origin, scale, jobs.house.offset, len(rows), pointer)
	draw_ingame_bevel(gui, origin, list.x - 1, list.y - 1, list.w + 2, list.h + 2, scale)
	group_names := GOOD_GROUP_NAMES
	rl.BeginScissorMode(i32(origin.x + f32(list.x) * s), i32(origin.y + f32(list.y) * s), i32(f32(width) * s), i32(f32(list.h) * s))
	for good, row in rows {
		y := list.y + jobs.house.offset + row * INGAME_ROW
		if y + INGAME_ROW <= list.y || y >= list.y + list.h { continue }
		// A group heading: its name in the gold ramp, flush left, not selectable.
		if group, heading := storage_row_heading(good); heading {
			_ = draw_ingame_text(gui, .Small, .Gold, origin, list.x + 2, y + 1, group_names[group], scale)
			continue
		}
		if stock.required[good] > 0 { draw_ingame_sprite(gui, assets, STORAGE_MARK_REQUIRED, origin, list.x + 2, y + 4, scale) }
		if stock.minimum[good] > 0 { draw_ingame_sprite(gui, assets, STORAGE_MARK_MINIMUM, origin, list.x + 8, y + 4, scale) }
		units := stock_units(stock, good)
		ramp := units > 0 ? Ingame_Ramp.White : Ingame_Ramp.Dim
		_ = draw_ingame_text(gui, .Small, ramp, origin, list.x + 15, y + 1, good_name(&ve.goods, good), scale)
		amount := fmt.tprintf("%d", units)
		_ = draw_ingame_text(gui, .Small, ramp, origin, list.x + width - 4 - ingame_text_width(gui, .Small, amount), y + 1, amount, scale)
		if on_row && row == hovered { draw_ingame_outline(origin, list.x, y, width, INGAME_ROW, scale, gui.palette[INGAME_HOVER_OUTLINE_INDEX]) }
		if good == jobs.house.good { draw_ingame_outline(origin, list.x, y, width, INGAME_ROW, scale, gui.palette[INGAME_SELECTED_OUTLINE_INDEX]) }
	}
	rl.EndScissorMode()
	if len(rows) > ingame_list_visible_rows(list) {
		up, down := ingame_list_arrows(list)
		for arrow, i in ([2][2]int{up, down}) {
			sprite := i == 0 ? 170 : 171
			state := button_state(jobs, panel_hit(origin, scale, arrow[0] - 8, arrow[1] - 8, 16, 16, pointer))
			draw_ingame_sprite(gui, assets, sprite, origin, arrow[0], arrow[1], scale, "", true)
			draw_ingame_sprite(gui, assets, sprite, origin, arrow[0], arrow[1], scale, ingame_button_remap(.Yellow, state))
		}
	}

	// The selected good: its count (a store has no limit), then its required
	// (green marker) and minimum (red marker).
	good := jobs.house.good
	line := fmt.tprintf("%s: %d", good_name(&ve.goods, good), stock_units(stock, good))
	_ = draw_ingame_text(gui, .Small, .White, origin, list.x, STORAGE_GOOD_ROW_Y + 1, line, scale)
	draw_ingame_sprite(gui, assets, STORAGE_MARK_REQUIRED, origin, list.x + 2, STORAGE_POLICY_ROW_Y + 4, scale)
	_ = draw_ingame_text(gui, .Small, .White, origin, list.x + 9, STORAGE_POLICY_ROW_Y + 1, fmt.tprintf("Required %d", stock.required[good]), scale)
	draw_ingame_sprite(gui, assets, STORAGE_MARK_MINIMUM, origin, 150, STORAGE_POLICY_ROW_Y + 4, scale)
	_ = draw_ingame_text(gui, .Small, .White, origin, 157, STORAGE_POLICY_ROW_Y + 1, fmt.tprintf("Minimum %d", stock.minimum[good]), scale)
	for button in STORAGE_BUTTONS {
		state := button_state(jobs, panel_hit(origin, scale, button.x, button.y, button.w, button.h, pointer))
		draw_ingame_button(gui, assets, button.sprite, origin, button.x, button.y, button.w, button.h, scale, .Small, state)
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
	families := make([dynamic]Family_Group, context.temp_allocator)
	house_people(&jobs.session, house_workplace(viewer, index), &people, &families)
	labels := make([dynamic]u8, context.temp_allocator)
	for settler, i in people {
		if i > 0 { append(&labels, "; ") }
		append(&labels, house_person_label(jobs, settler, house_workplace(viewer, index)))
		append(&labels, fmt.tprintf(" (%v)", jobs.session.settlers[settler].slot))
	}
	rows := make([dynamic]int, context.temp_allocator)
	if kind == .School { house_school_rows(jobs, house.player, &rows) }
	info := ""
	if kind == .Storage { info = storage_capacity_text(viewer, index) }

	scale := ingame_gui_scale(height)
	origin := house_window_origin(kind, width, height, scale)
	// The first figure in the box answers on one of its opaque pixels, and not
	// just above the box, where it is clipped away.
	figure_check := "none"
	figure_ok := true
	if panel.has_people && len(people) > 0 {
		figures, _ := house_figures(viewer, index, origin, scale)
		settler, point := figures.settlers[0], figures.points[0]
		hit, hit_at := false, rl.Vector2{}
		if _, body, found := house_figure_texture(viewer, settler); found {
			rect := mission_creature_rect(&viewer.map_view.textures[body], point, f32(scale))
			scan: for y := rect.y; y < rect.y + rect.height; y += 1 {
				for x := rect.x; x < rect.x + rect.width; x += 1 {
					at := rl.Vector2{x + 0.5, y + 0.5}
					if picked, on := house_figure_at(viewer, panel, origin, figures.settlers[:len(people)], figures.points[:len(people)], scale, at); on && picked == settler {
						hit, hit_at = true, at
						break scan
					}
				}
			}
		}
		above := rl.Vector2{hit_at.x, origin.y + f32(panel.people[1]) * f32(scale) - 1}
		_, above_hit := house_figure_at(viewer, panel, origin, figures.settlers[:len(people)], figures.points[:len(people)], scale, above)
		figure_ok = hit && !above_hit
		figure_check = fmt.tprintf("hit=%v at=%.0f,%.0f above box=%v", hit, hit_at.x - origin.x, hit_at.y - origin.y, above_hit)
	}
	click :: proc(viewer: ^Viewer, point: rl.Vector2, width, height: i32) -> bool {
		return viewer_game_pointer(viewer, Game_Pointer{position = point, left_pressed = true, left_down = true}, width, height)
	}
	body_taken := click(viewer, origin + rl.Vector2{f32(panel.name_x + 2), f32(panel.name_y)} * f32(scale), width, height)
	body_kept := body_taken && viewer.selected_house == index
	buttons := house_window_buttons(kind, house.player == viewer_local_player(viewer), house_state(viewer, index))
	close := buttons.buttons[0]
	close_taken := click(viewer, origin + rl.Vector2{f32(close.x + close.w / 2), f32(close.y + close.h / 2)} * f32(scale), width, height)
	close_clears := close_taken && viewer.selected_house < 0 && viewer.selected_creature < 0
	viewer_select_house(viewer, index)
	escape_clears := viewer_jobs_take_escape(viewer) && viewer.selected_house < 0
	// A school with two pupils: a click on the second's slot chooses him inside
	// the window, which stays open (0x44b711).
	pupil_check := "none"
	pupil_ok := true
	if kind == .School {
		pupils, pupil_count := house_pupils(jobs.session.settlers[:], people[:])
		if pupil_count < 2 {
			pupil_check = fmt.tprintf("skipped (%d pupils)", pupil_count)
		} else {
			viewer_select_house(viewer, index)
			slot := HOUSE_SCHOOL_SLOT
			point := origin + rl.Vector2{f32(slot[0] + slot[2] / 2), f32(slot[1] + HOUSE_SCHOOL_SLOT_STEP + slot[3] / 2)} * f32(scale)
			taken := click(viewer, point, width, height)
			chosen := house_school_pupil_slot(pupils[:pupil_count], jobs.house.pupil, jobs.house.has_pupil)
			pupil_ok = taken && viewer.selected_house == index && viewer.selected_creature < 0 && chosen == 1
			pupil_check = fmt.tprintf("taken=%v open=%v chosen=%d", taken, viewer.selected_house == index, chosen)
		}
	}
	// The player's storage: the capacity line reads used/total, a click on the
	// second list row selects its good, and its - / + buttons step the good's
	// limit by 1, by 10 with Shift, and its required; the store is restored.
	storage_check := "none"
	storage_ok := true
	if kind == .Storage {
		stock := house_store(viewer, index)
		goods := make([dynamic]int, context.temp_allocator)
		storage_list_goods(&jobs.economy.goods, jobs.economy.has_goods, &goods)
		if stock == nil || len(goods) < 2 {
			storage_ok = false
			storage_check = "no store"
		} else {
			saved := stock^
			viewer_select_house(viewer, index)
			press :: proc(viewer: ^Viewer, origin: rl.Vector2, scale: i32, x, y: int, shift: bool, width, height: i32) -> bool {
				point := origin + rl.Vector2{f32(x), f32(y)} * f32(scale)
				return viewer_game_pointer(viewer, Game_Pointer{position = point, left_pressed = true, left_down = true, shift = shift}, width, height)
			}
			centre :: proc(command: Store_Command) -> (int, int) {
				b := STORAGE_BUTTONS[command]
				return b.x + b.w / 2, b.y + b.h / 2
			}
			list := STORAGE_LIST
			jobs.house.offset = 0
			row_taken := press(viewer, origin, scale, list.x + 20, list.y + INGAME_ROW + 6, false, width, height)
			good := jobs.house.good
			selected := row_taken && good == goods[1]
			rx, ry := centre(.Required_Up)
			press(viewer, origin, scale, rx, ry, true, width, height)
			required := stock.required[good]
			// The capacity line: the goods held, no total (a store has no limit).
			text := storage_capacity_text(viewer, index)
			line_ok := !strings.contains(text, "/") && strings.contains(text, fmt.tprintf("%d", store_used(stock)))
			stock^ = saved
			// The reload path of config/economy.yaml, as when the file changes on
			// disk: a forgotten time reads as a change.
			jobs.economy.config_time = {}
			reloaded := viewer_economy_reload_if_changed(viewer)
			storage_ok = selected && required == 10 && line_ok && reloaded
			storage_check = fmt.tprintf("line=%q selected=%v good=%d required +10=%d config reload=%v reloads=%d", text, selected, good, required, reloaded, jobs.economy.config_reloads)
		}
	}
	fmt.printfln("SMOKE GAME house window %s house=%d cell=%d,%d player=%d kind=%v name=%q info=%q frame=%d size=%dx%d shown=%v people=%d families=%v [%s] school rows=%d body click taken=%v selection kept=%v close taken=%v deselects=%v escape closes=%v second pupil click %s figure %s storage %s",
		path, index, house.x, house.y, house.player, kind, house_display_name(viewer, index), info, panel.sprite, panel.width, panel.height, shown,
		len(people), families[:], string(labels[:]), len(rows), body_taken, body_kept, close_taken, close_clears, escape_clears, pupil_check, figure_check, storage_check)
	return shown && len(people) >= min_people && body_kept && close_clears && escape_clears && pupil_ok && figure_ok && storage_ok && (kind != .School || len(rows) > 0) && (kind != .Storage || info != "")
}

// smoke_busy_house returns the local player's house of a window kind with the
// most people at work or study there, -1 when the player has none.
smoke_busy_house :: proc(viewer: ^Viewer, kind: House_Window_Kind) -> int {
	best, best_people := -1, -1
	for house, index in viewer.map_view.mission_houses {
		if house.player != viewer_local_player(viewer) || house_kind(viewer, index) != kind { continue }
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
