package cultures

import "core:fmt"
import "core:math"
import rl "vendor:raylib"

// The original's in-game windows for a settler, drawn with its own art
// (viewer_ingame_gui.odin) at the positions Cultures.exe uses:
//
// - The settler window (0x44d3b0), at the window's bottom-right corner: a man's
//   (mode 1, 212x380, sprite 123) with his trade, education bar, status icons,
//   info lines, diplomas, needs rows and bonus points; everyone else's (mode 2,
//   212x240, sprite 167) with the type line, status icons and the food and sleep
//   bars. Both carry a live view of the settler and a bar of function buttons.
// - The Change Trade list (0x4418ee, 232x270, sprite 173), opened at the mouse.
//   The school's course list uses the same window.
// - The command ring (0x44c030): a right-click on one of the player's settlers
//   puts round buttons around the mouse.
// - Target picking: Go to and Assign workplace wait for a left-click on the map,
//   with a hint under the pointer (0x4346c5, 0x4418b0).
//
// The ring offers only the commands the session carries out: Go to, Assign
// workplace, Detach workplace and Change profession. The original also offers
// homes, spouses, building and work-range commands for the same settler.

SETTLER_WINDOW_WIDTH :: 212
SETTLER_MAN_HEIGHT :: 380
SETTLER_OTHER_HEIGHT :: 240
SETTLER_MAN_SPRITE :: 123
SETTLER_OTHER_SPRITE :: 167

TRADE_WINDOW_WIDTH :: 232
TRADE_WINDOW_HEIGHT :: 270
TRADE_WINDOW_SPRITE :: 173
TRADE_LIST_X :: 18
TRADE_LIST_Y :: 30
TRADE_LIST_W :: 196
TRADE_LIST_H :: 218
// Listbox rows are 12 pixels; a list longer than the box scrolls a third of
// its height, six rows, per arrow click or wheel step (0x448e0f, 0x448dd4).
INGAME_ROW :: 12
TRADE_VISIBLE_ROWS :: TRADE_LIST_H / INGAME_ROW
TRADE_SCROLL_ROWS :: TRADE_LIST_H / 3 / INGAME_ROW

// The ring's first coin sits 50 pixels above the mouse and the next ones follow
// clockwise 40 degrees apart; a ring that comes round again continues 35 pixels
// further out at 30 degrees (0x44c1f3).
RING_RADIUS :: 50
RING_STEP_DEGREES :: 40
RING_OUTER_STEP :: 35
RING_OUTER_STEP_DEGREES :: 30
RING_COIN :: 32

// Jobs the ring and the workplace rules single out [D jobdescription.cif].
JOB_CONSTRUCTOR :: 55
JOB_CONSTRUCTOR_MASTER :: 11
JOB_MERCHANT :: 72
JOB_SCOUT :: 73

// Texts of ONGAME_MISC (lib 0) and ONGAME_MISC_2 (lib 1).
TEXT_WANTS_TO_BE :: 109
TEXT_NOTHING_TO_DO :: 110
TEXT_DIPLOMAS :: 115
TEXT_DIPLOMA_ROW :: 116
TEXT_NEED_FIRST :: 382 // Food, Sleep, Entertainment, Religion
TEXT_MAN :: 386
TEXT_WOMAN :: 387
TEXT_CHILD :: 388
TEXT_CHOOSE_WORKPLACE :: 398
// "Choose a stock", the trade post picking's hint (mode 3 sub 3).
TEXT_CHOOSE_STOCK :: 399
TEXT_SEND_TO :: 411
TEXT_POINTS_AVAILABLE :: 6
TEXT_NO_POINTS :: 7

Settler_Class :: enum {
	Man,
	Soldier,
	Woman,
	Child,
}

// settler_class reads a job type's MasterType bits: children and babies,
// soldiers, then men and women [D].
settler_class :: proc(book: ^Job_Book, job: int) -> Settler_Class {
	job_type, ok := job_type_for(book, job)
	if !ok { return .Man }
	if job_type.flags & (MASTER_TYPE_CHILD | MASTER_TYPE_BABY) != 0 { return .Child }
	if job_type.flags & MASTER_TYPE_SOLDIER != 0 { return .Soldier }
	if job_type.flags & MASTER_TYPE_MALE != 0 { return .Man }
	return .Woman
}

Trade_Window_Kind :: enum {
	Change_Trade,
	School,
}

// Trade_Window is the open Change Trade or school list; its rows are jobs.options.
Trade_Window :: struct {
	open:        bool,
	kind:        Trade_Window_Kind,
	settler:     int,
	school:      int,
	origin:      rl.Vector2, // top-left corner in window pixels
	first:       int,        // first shown row
	dragging:    bool,
	drag_offset: rl.Vector2,
}

Ring_Command :: enum {
	Go_To,
	Assign_Workplace,
	Detach_Workplace,
	// The merchant's posts: 11021/11022 assign (picking mode 3 sub 3, command
	// 23), 11023/11024 clear (command 24).
	Assign_First_Post,
	Assign_Second_Post,
	Clear_First_Post,
	Clear_Second_Post,
	Change_Profession,
	// Row A for soldiers and scouts: 11015 Sleep! (115), 11016 Eat! (108,
	// picking mode 13 sub 6). Stop! (11017) is not built.
	Sleep,
	Eat,
	// Rows H, I, K, L: 11003 Assign a home (100, picking mode 3 sub 1), 11004
	// Detach a home (104), 11030 Search spouse (112), 11032 / 11033 Get a boy
	// (107) / a girl (109).
	Assign_Home,
	Detach_Home,
	Search_Spouse,
	Get_Boy,
	Get_Girl,
}

MAX_RING_COMMANDS :: len(Ring_Command)

Settler_Ring :: struct {
	open:    bool,
	settler: int,
	centre:  rl.Vector2, // the mouse at the click, in window pixels
}

Job_Picking :: enum {
	None,
	Walk,
	Workplace,
	// A merchant's trading post (Job_View.picking_post: 0 or 1).
	Trade_Post,
	// Eat!'s cell (mode 13 sub 6) and Assign a home's dwelling (mode 3 sub 1).
	Eat,
	Home,
}

// Ring_Command_Art is a command's coin: its sprite and remap kind (button
// table 0x4b2f30; Go to is kind 1, red, the job commands kind 2, yellow).
Ring_Command_Art :: struct {
	sprite: int,
	kind:   Ingame_Button_Kind,
}

RING_COMMAND_ART := [Ring_Command]Ring_Command_Art{
	.Go_To             = {110, .Red},
	.Assign_Workplace  = {101, .Yellow},
	.Detach_Workplace  = {105, .Yellow},
	// Sprites from the manual's icons (gui_art_inventory.md §3); their remap
	// kind was not read from the button table [A: yellow, as the job commands].
	.Assign_First_Post  = {158, .Yellow},
	.Assign_Second_Post = {159, .Yellow},
	.Clear_First_Post   = {160, .Yellow},
	.Clear_Second_Post  = {161, .Yellow},
	.Change_Profession = {103, .Yellow},
	// Home and spouse coins are green (kind 3, settler_window_ring.md §2); the
	// soldier and birth coins' kinds were not read [A: yellow], nor Detach a
	// home's [A: green, as the home coin].
	.Sleep         = {115, .Yellow},
	.Eat           = {108, .Yellow},
	.Assign_Home   = {100, .Green},
	.Detach_Home   = {104, .Green},
	.Search_Spouse = {112, .Green},
	.Get_Boy       = {107, .Yellow},
	.Get_Girl      = {109, .Yellow},
}

// settler_ring_commands lists the ring's commands for a settler in the
// original's order (0x44c588): Go to for anyone but a child; Assign workplace
// for a man who is not a scout or merchant, and Detach when he has one; for a
// merchant, per post Clear when it is set, else Assign (row D; Change trade
// agreement is left out with trading); Change profession for a grown man who
// is not a soldier. `posts` are the merchant's (economy_merchant_posts).
settler_ring_commands :: proc(session: ^Job_Session, settler: int, posts := [2]int{MERCHANT_NO_POST, MERCHANT_NO_POST}) -> (commands: [MAX_RING_COMMANDS]Ring_Command, count: int) {
	if settler < 0 || settler >= len(session.settlers) { return }
	entry := &session.settlers[settler]
	job := entry.jobs.job
	class := settler_class(&session.book, job)
	add :: proc(commands: ^[MAX_RING_COMMANDS]Ring_Command, count: ^int, command: Ring_Command) {
		commands[count^] = command
		count^ += 1
	}
	if class != .Child { add(&commands, &count, .Go_To) }
	// Row A: a directly controlled type (WalkOn 256) gets Sleep! and Eat!.
	if needs_profile(session, settler).controlled {
		add(&commands, &count, .Sleep)
		add(&commands, &count, .Eat)
	}
	// Row B offers soldiers Assign workplace too: only a barracks takes them.
	if settler_takes_workplaces(&session.book, job) || class == .Soldier {
		add(&commands, &count, .Assign_Workplace)
		if entry.workplace >= 0 { add(&commands, &count, .Detach_Workplace) }
	}
	if job == JOB_MERCHANT {
		add(&commands, &count, posts[0] >= 0 ? .Clear_First_Post : .Assign_First_Post)
		add(&commands, &count, posts[1] >= 0 ? .Clear_Second_Post : .Assign_Second_Post)
	}
	if job_takes_trades(&session.book, job) { add(&commands, &count, .Change_Profession) }
	// Rows H and I: anyone but a child; Detach while he has a home.
	if settler_is_adult(session, settler) {
		add(&commands, &count, .Assign_Home)
		if entry.has_home { add(&commands, &count, .Detach_Home) }
	}
	// Row K: an unmarried adult who is no soldier; row L: a fertile woman.
	if settler_is_adult(session, settler) && !entry.has_partner && class != .Soldier { add(&commands, &count, .Search_Spouse) }
	if family_fertile(session, settler) {
		add(&commands, &count, .Get_Boy)
		add(&commands, &count, .Get_Girl)
	}
	return
}

// settler_takes_workplaces: a man who is not a scout or merchant. The original
// offers it to soldiers as well; the session has no workplace that takes them.
settler_takes_workplaces :: proc(book: ^Job_Book, job: int) -> bool {
	return settler_class(book, job) == .Man && job != JOB_SCOUT && job != JOB_MERCHANT
}

// trade_change_picks_workplace: after a change of trade, a man goes straight on
// to choose his workplace unless his new trade has none to choose (0x4418ee's
// handler): constructor, civilian, scout, merchant and the soldier ranks.
trade_change_picks_workplace :: proc(book: ^Job_Book, job: int) -> bool {
	switch job {
	case JOB_CONSTRUCTOR, JOB_CONSTRUCTOR_MASTER, CIVILIAN_JOB, JOB_SCOUT, JOB_MERCHANT: return false
	}
	return settler_class(book, job) == .Man
}

// ring_coin_rect is the window rectangle of the ring's index-th coin around
// centre: (cx + sin(a)·r − 16, cy − 16 − cos(a)·r) in the original's pixels,
// the offsets truncated, then scaled.
ring_coin_rect :: proc(index: int, centre: rl.Vector2, scale: i32) -> rl.Rectangle {
	angle, radius, step := 0, RING_RADIUS, RING_STEP_DEGREES
	for _ in 0 ..< index {
		angle += step
		if angle >= 360 { angle -= 360; radius += RING_OUTER_STEP; step = RING_OUTER_STEP_DEGREES }
	}
	radians := math.to_radians(f64(angle))
	dx := int(math.sin(radians) * f64(radius))
	dy := int(math.cos(radians) * f64(radius))
	s := f32(scale)
	return rl.Rectangle{centre.x + f32(dx - RING_COIN / 2) * s, centre.y - f32(RING_COIN / 2 + dy) * s, RING_COIN * s, RING_COIN * s}
}

// ring_coin_at is the coin under a window point: within the coin's round face.
ring_coin_at :: proc(count: int, centre: rl.Vector2, scale: i32, pointer: rl.Vector2) -> (index: int, ok: bool) {
	for i in 0 ..< count {
		rect := ring_coin_rect(i, centre, scale)
		middle := rl.Vector2{rect.x + rect.width / 2, rect.y + rect.height / 2}
		radius := rect.width / 2
		offset := pointer - middle
		if offset.x * offset.x + offset.y * offset.y <= radius * radius { return i, true }
	}
	return -1, false
}

// Panel geometry: every window is laid out in the original's pixels from its
// top-left corner and drawn at a whole-number scale.

panel_hit :: proc(origin: rl.Vector2, scale: i32, x, y, w, h: int, pointer: rl.Vector2) -> bool {
	s := f32(scale)
	return rl.CheckCollisionPointRec(pointer, rl.Rectangle{origin.x + f32(x) * s, origin.y + f32(y) * s, f32(w) * s, f32(h) * s})
}

settler_window_height :: proc(class: Settler_Class) -> int {
	return class == .Man || class == .Soldier ? SETTLER_MAN_HEIGHT : SETTLER_OTHER_HEIGHT
}

// settler_window_origin anchors the window to the screen's bottom-right corner.
settler_window_origin :: proc(class: Settler_Class, screen_width, screen_height: i32, scale: i32) -> rl.Vector2 {
	return rl.Vector2{f32(screen_width - SETTLER_WINDOW_WIDTH * scale), f32(screen_height - i32(settler_window_height(class)) * scale)}
}

Settler_Button :: enum {
	Close,
	Bonus_Strength,
	Bonus_Stamina,
	Bonus_Rhetoric,
	Bonus_Piety,
	Jump_To_Settler,
	Jump_To_Workplace,
	Follow,
}

Gui_Button :: struct {
	id:         Settler_Button,
	sprite:     int,
	x, y, w, h: int,
	kind:       Ingame_Button_Kind,
}

Settler_Buttons :: struct {
	buttons: [len(Settler_Button)]Gui_Button,
	count:   int,
}

// NEED_ROWS_Y are the needs rows' tops in a man's window (table 0x4b37e8).
NEED_ROWS_Y := [Characteristic]int{.Strength = 252, .Stamina = 272, .Rhetoric = 292, .Piety = 312}

// settler_window_buttons lists the window's buttons: the close box, a man's
// four "+" buttons beside the needs rows, and the function bar at h-30, built
// from the command list's bar entries (0x44c588): jump to the settler, jump to
// his workplace when he has one, and observe. Rename and minimise are left out.
settler_window_buttons :: proc(class: Settler_Class, has_workplace: bool) -> (list: Settler_Buttons) {
	add :: proc(list: ^Settler_Buttons, button: Gui_Button) {
		list.buttons[list.count] = button
		list.count += 1
	}
	add(&list, Gui_Button{id = .Close, sprite = 122, x = 183, y = 10, w = 19, h = 19, kind = .Small})
	man := class == .Man || class == .Soldier
	if man {
		ids := [Characteristic]Settler_Button{.Strength = .Bonus_Strength, .Stamina = .Bonus_Stamina, .Rhetoric = .Bonus_Rhetoric, .Piety = .Bonus_Piety}
		for id, characteristic in ids {
			add(&list, Gui_Button{id = id, sprite = 117, x = 168, y = NEED_ROWS_Y[characteristic] - 2, w = 16, h = 18, kind = .Small})
		}
	}
	bar_y := settler_window_height(class) - 30
	slot := 0
	bar := [3]Gui_Button{
		{id = .Jump_To_Settler, sprite = 125},
		{id = .Jump_To_Workplace, sprite = 118},
		{id = .Follow, sprite = 232},
	}
	for button in bar {
		if button.id == .Jump_To_Workplace && !has_workplace { continue }
		entry := button
		entry.x, entry.y, entry.w, entry.h, entry.kind = 11 + 20 * slot, bar_y, 20, 20, .Small
		add(&list, entry)
		slot += 1
		// Rename (143) follows in the original; its slot stays empty here, so the
		// buttons after it keep their places.
		if button.id == .Jump_To_Settler { slot += 1 }
	}
	return
}

// Status icons (table 0x4b3790): a lit and a dark sprite each, shown by class.
// Only the workplace is known to the session; the goods, home and partner are
// not modelled, so their icons stay dark.
Status_Icon :: enum {
	Beer,
	Workplace,
	Wooden_Tool,
	Iron_Tool,
	Shoes,
	Home,
	Partner,
	Crockery,
	Furniture,
	Oil,
}

STATUS_ICON_SPRITES := [Status_Icon][2]int{
	.Beer = {219, 220}, .Workplace = {203, 204}, .Wooden_Tool = {205, 206}, .Iron_Tool = {207, 208},
	.Shoes = {209, 210}, .Home = {211, 212}, .Partner = {213, 214}, .Crockery = {215, 216},
	.Furniture = {217, 218}, .Oil = {223, 224},
}

STATUS_ICONS_BY_CLASS := [Settler_Class]bit_set[Status_Icon]{
	.Soldier = {.Beer, .Shoes, .Home, .Partner, .Crockery, .Furniture, .Oil},
	.Man     = {.Workplace, .Wooden_Tool, .Iron_Tool, .Shoes, .Home, .Partner, .Crockery, .Furniture, .Oil},
	.Woman   = {.Home, .Partner, .Crockery, .Furniture, .Oil},
	.Child   = {.Home, .Crockery, .Furniture, .Oil},
}

// NEED_ICONS are the two status icons drawn on each needs row (0x4b37e8).
NEED_ICONS := [Characteristic][2]Maybe(Status_Icon){
	.Strength = {.Shoes, .Crockery},
	.Stamina  = {.Shoes, .Furniture},
	.Rhetoric = {.Partner, nil},
	.Piety    = {.Oil, nil},
}

NEED_FOR_ROW := [Characteristic]Need{.Strength = .Food, .Stamina = .Sleep, .Rhetoric = .Conversation, .Piety = .Religion}

// status_icon_lit: what he owns (needs.odin): his workplace, gear, home and
// partner, and his home's crockery, furniture and burning oil.
status_icon_lit :: proc(entry: ^Job_Settler, icon: Status_Icon, comfort: House_Comfort = {}) -> bool {
	gear := entry.needs.gear
	switch icon {
	case .Workplace: return entry.workplace >= 0
	case .Beer: return .Beer in gear
	case .Wooden_Tool: return .Wooden_Tool in gear
	case .Iron_Tool: return .Iron_Tool in gear
	case .Shoes: return .Shoes in gear
	case .Home: return entry.has_home
	case .Partner: return entry.has_partner
	case .Crockery: return entry.has_home && comfort.items[.Crockery] > 0
	case .Furniture: return entry.has_home && comfort.items[.Furniture] > 0
	case .Oil: return entry.has_home && comfort.fire_lit
	}
	return false
}

// settler_home_comfort is his home's comfort record, empty without one.
settler_home_comfort :: proc(viewer: ^Viewer, entry: ^Job_Settler) -> House_Comfort {
	comfort := &viewer.jobs.economy.economy.needs.comfort
	if !viewer.jobs.economy.active || !entry.has_home || entry.home < 0 || entry.home >= len(comfort) { return {} }
	return comfort[entry.home]
}

// settler_need_percent is a need row's bar: food and sleep of 10000,
// conversation and religion of 250 (0x44dda6); full for an untracked settler.
settler_need_percent :: proc(viewer: ^Viewer, entry: ^Job_Settler, need: Need) -> int {
	return need_percent(&viewer.jobs.economy.economy.needs.config, &entry.needs, need)
}

// Trade list geometry: the listbox (Ingame_List, viewer_house_gui.odin) at
// (18, 30, 196, 218).
TRADE_LIST :: Ingame_List{TRADE_LIST_X, TRADE_LIST_Y, TRADE_LIST_W, TRADE_LIST_H}

trade_list_row_width :: proc(count: int) -> int { return ingame_list_row_width(TRADE_LIST, count) }

trade_list_clamp_first :: proc(first, count: int) -> int { return ingame_list_clamp_first(TRADE_LIST, first, count) }

// trade_list_row_at is the row under a window point, if a shown row is there.
trade_list_row_at :: proc(origin: rl.Vector2, scale: i32, first, count: int, pointer: rl.Vector2) -> (row: int, ok: bool) {
	return ingame_list_row_at(TRADE_LIST, origin, scale, first, count, pointer)
}

// trade_list_row_centre is the window point in the middle of a shown row.
trade_list_row_centre :: proc(origin: rl.Vector2, scale: i32, first, count, row: int) -> rl.Vector2 {
	s := f32(scale)
	return rl.Vector2{origin.x + f32(TRADE_LIST_X + trade_list_row_width(count) / 2) * s, origin.y + (f32(TRADE_LIST_Y + (row - first) * INGAME_ROW) + INGAME_ROW / 2) * s}
}

// The listbox's scroll arrows sit 10 pixels in from its right corners.
TRADE_ARROW_UP := [2]int{TRADE_LIST_X + TRADE_LIST_W - 10, TRADE_LIST_Y + 10}
TRADE_ARROW_DOWN := [2]int{TRADE_LIST_X + TRADE_LIST_W - 10, TRADE_LIST_Y + TRADE_LIST_H - 10}
TRADE_MOVE_BUTTON := [4]int{TRADE_WINDOW_WIDTH - 54, 6, 19, 19}
TRADE_CLOSE_BUTTON := [4]int{TRADE_WINDOW_WIDTH - 29, 6, 19, 19}

// trade_window_place puts the window at the mouse, 10 left and 20 below, kept on
// the screen (0x43fe6b).
trade_window_place :: proc(pointer: rl.Vector2, screen_width, screen_height: i32, scale: i32) -> rl.Vector2 {
	s := f32(scale)
	return trade_window_clamp(rl.Vector2{pointer.x - 10 * s, pointer.y + 20 * s}, screen_width, screen_height, scale)
}

trade_window_clamp :: proc(origin: rl.Vector2, screen_width, screen_height: i32, scale: i32) -> rl.Vector2 {
	s := f32(scale)
	return rl.Vector2{
		clamp(origin.x, 0, max(f32(screen_width) - TRADE_WINDOW_WIDTH * s, 0)),
		clamp(origin.y, 0, max(f32(screen_height) - TRADE_WINDOW_HEIGHT * s, 0)),
	}
}

// trade_row_text indents a row as the original does: nothing at the top level,
// otherwise two spaces, five more per level below the first, then the indent
// arrow (0xa7) and two spaces before the trade's name.
trade_row_text :: proc(depth: int, name: string) -> string {
	if depth <= 0 { return name }
	buffer := make([dynamic]u8, 0, 2 + 5 * (depth - 1) + 3 + len(name), context.temp_allocator)
	append(&buffer, "  ")
	for _ in 1 ..< depth { append(&buffer, "     ") }
	append(&buffer, 0xa7, ' ', ' ')
	append(&buffer, name)
	return string(buffer[:])
}

// Trade_Order_Row is a record of the list order table at 0x4b3d68: a trainee
// job, its master job (-1 for none) and the row's indent. Change Trade lists its
// rows in this order rather than the data's technology tree.
Trade_Order_Row :: struct {
	trainee, master, indent: int,
}

TRADE_ORDER := [?]Trade_Order_Row{
	{0, -1, 0}, {55, 11, 0}, {60, 17, 0}, {72, -1, 1},
	{50, 7, 0}, {59, 16, 1}, {64, 28, 2}, {77, 34, 2}, {75, 32, 3},
	{57, 14, 0}, {68, 23, 1}, {66, 21, 1}, {74, 31, 2}, {67, 22, 3}, {76, 33, 3}, {78, 35, 3},
	{51, 8, 1}, {91, 37, 2}, {93, 39, 3},
	{58, 15, 0}, {61, 18, 1}, {62, 19, 2}, {92, 38, 3},
	{52, 9, 1}, {53, 10, 1}, {90, 36, 2},
	{56, 12, 0}, {65, 26, 1}, {70, 25, 2}, {63, 20, 1}, {71, 27, 2},
	{54, 13, 0}, {73, -1, 0},
	{82, -1, 0}, {83, -1, 1}, {84, -1, 2}, {85, -1, 0}, {86, -1, 1}, {87, -1, 2}, {79, -1, 0}, {80, -1, 1}, {81, -1, 2},
}

// trade_order_place is a job's place and indent in the order table; a job the
// table lacks goes after every listed one.
trade_order_place :: proc(job: int) -> (place, indent: int, listed: bool) {
	for row, i in TRADE_ORDER {
		if row.trainee == job || row.master == job { return i, row.indent, true }
	}
	return len(TRADE_ORDER), 0, false
}

// order_trade_rows puts the rows in the original's order with its indents,
// keeping unlisted rows, in their own order and depth, at the end.
order_trade_rows :: proc(options: []Trade_Option) {
	for &option in options {
		if _, indent, listed := trade_order_place(option.job); listed { option.depth = indent }
	}
	for i in 1 ..< len(options) {
		for j := i; j > 0; j -= 1 {
			a, _, _ := trade_order_place(options[j].job)
			b, _, _ := trade_order_place(options[j - 1].job)
			if a >= b { break }
			options[j], options[j - 1] = options[j - 1], options[j]
		}
	}
}

// job_raw_name is a job's name row verbatim, a master's with its "[ " crown.
job_raw_name :: proc(jobs: ^Job_View, job: int) -> string {
	book := &jobs.session.book
	index, ok := job_type_index(book, job)
	if !ok { return "?" }
	if jobs.has_creature_names {
		if name, found := job_display_name(book, &jobs.creature_names, index); found { return name }
	}
	return book.types[index].name
}

// open_trade_window opens Change Trade (or the school's course list) for the
// settler at a window point, the current trade's row shown.
open_trade_window :: proc(jobs: ^Job_View, kind: Trade_Window_Kind, settler, school: int, pointer: rl.Vector2, screen_width, screen_height: i32) -> bool {
	session := &jobs.session
	clear(&jobs.options)
	switch kind {
	case .Change_Trade:
		// The rows are the settler's own player's offers; the order that picks
		// one is still checked against the local player.
		job_session_trade_options(session, settler, &jobs.options, session.settlers[settler].player)
	case .School:
		tree := make([dynamic]Trade_Option)
		defer delete(tree)
		job_trade_order(&session.book, &tree)
		for node in tree {
			if school_teaches(&session.book, job_session_tribe(session, settler), &session.settlers[settler].jobs, node.job) { append(&jobs.options, node) }
		}
	}
	if len(jobs.options) == 0 { jobs.trade.open = false; return false }
	order_trade_rows(jobs.options[:])
	current := 0
	for option, i in jobs.options { if option.current { current = i } }
	scale := ingame_gui_scale(screen_height)
	jobs.trade = Trade_Window{
		open    = true,
		kind    = kind,
		settler = settler,
		school  = school,
		origin  = trade_window_place(pointer, screen_width, screen_height, scale),
		first   = trade_list_clamp_first(current - TRADE_VISIBLE_ROWS / 2, len(jobs.options)),
	}
	jobs.ring.open = false
	return true
}

// choose_trade_row carries out a click on a row and closes the window.
choose_trade_row :: proc(viewer: ^Viewer, row: int) {
	jobs := &viewer.jobs
	session := &jobs.session
	settler := jobs.trade.settler
	option := jobs.options[row]
	jobs.trade.open = false
	switch jobs.trade.kind {
	case .Change_Trade:
		// Choosing the current trade changes nothing and keeps the workplace.
		if option.current { return }
		if ok, _ := viewer_player_command(viewer, viewer_local_player(viewer), Command_Change_Trade{settler = settler, job = option.job}); !ok { return }
		job_notice(jobs, "Now %s%s", job_name(jobs, option.job), option.mastered ? " (master)" : "")
		if trade_change_picks_workplace(&session.book, option.job) { start_picking(jobs, .Workplace, settler) }
	case .School:
		ok, reason := viewer_player_command(viewer, viewer_local_player(viewer), Command_Enroll{settler = settler, school = jobs.trade.school, trainee = option.job})
		if ok { job_notice(jobs, "Studies %s at school", job_name(jobs, option.job)) } else { job_notice(jobs, "Cannot study: %v", reason) }
	}
}

// job_gui_ready loads the in-game GUI art once and reports whether the windows
// can be drawn; without it they neither open nor take input.
job_gui_ready :: proc(viewer: ^Viewer) -> bool {
	return ensure_ingame_gui(&viewer.jobs.gui, &viewer.assets)
}

// job_ring_commands is settler_ring_commands with the merchant's posts from
// the running economy.
job_ring_commands :: proc(jobs: ^Job_View, settler: int) -> (commands: [MAX_RING_COMMANDS]Ring_Command, count: int) {
	return settler_ring_commands(&jobs.session, settler, economy_merchant_posts(&jobs.economy.economy, settler))
}

start_picking :: proc(jobs: ^Job_View, picking: Job_Picking, settler: int) {
	jobs.picking = picking
	jobs.picking_settler = settler
	road_tool_stop(jobs)
	jobs.ring.open = false
	jobs.trade.open = false
	jobs.trade.dragging = false
}

// open_settler_ring opens the ring for one of the player's settlers at the mouse.
open_settler_ring :: proc(jobs: ^Job_View, settler: int, pointer: rl.Vector2) {
	_, count := job_ring_commands(jobs, settler)
	if count == 0 { return }
	jobs.ring = Settler_Ring{open = true, settler = settler, centre = pointer}
	jobs.trade.open = false
	jobs.picking = .None
}

run_ring_command :: proc(viewer: ^Viewer, command: Ring_Command, pointer: rl.Vector2, screen_width, screen_height: i32) {
	jobs := &viewer.jobs
	settler := jobs.ring.settler
	jobs.ring.open = false
	switch command {
	case .Go_To: start_picking(jobs, .Walk, settler)
	case .Assign_Workplace: start_picking(jobs, .Workplace, settler)
	case .Detach_Workplace:
		if ok, _ := viewer_player_command(viewer, viewer_local_player(viewer), Command_Detach_Workplace{settler = settler}); ok { job_notice(jobs, "Workplace taken away") }
	case .Change_Profession: _ = open_trade_window(jobs, .Change_Trade, settler, -1, pointer, screen_width, screen_height)
	case .Assign_First_Post, .Assign_Second_Post:
		start_picking(jobs, .Trade_Post, settler)
		jobs.picking_post = command == .Assign_First_Post ? 0 : 1
	case .Clear_First_Post, .Clear_Second_Post:
		if ok, _ := viewer_player_command(viewer, viewer_local_player(viewer), Command_Clear_Post{settler = settler, slot = command == .Clear_First_Post ? 0 : 1}); ok { job_notice(jobs, "Trading post cleared") }
	case .Sleep:
		if ok, reason := viewer_player_command(viewer, viewer_local_player(viewer), Command_Sleep{settler = settler}); !ok { job_notice(jobs, "Cannot sleep now: %v", reason) }
	case .Eat: start_picking(jobs, .Eat, settler)
	case .Assign_Home: start_picking(jobs, .Home, settler)
	case .Detach_Home:
		if ok, _ := viewer_player_command(viewer, viewer_local_player(viewer), Command_Detach_Home{settler = settler}); ok { job_notice(jobs, "Home taken away") }
	case .Search_Spouse:
		if ok, reason := viewer_player_command(viewer, viewer_local_player(viewer), Command_Search_Spouse{settler = settler}); ok {
			job_notice(jobs, "Looking for a spouse")
		} else {
			job_notice(jobs, "No spouse to be found: %v", reason)
		}
	case .Get_Boy, .Get_Girl:
		if ok, _ := viewer_player_command(viewer, viewer_local_player(viewer), Command_Give_Birth{settler = settler, boy = command == .Get_Boy}); ok {
			job_notice(jobs, command == .Get_Boy ? "A boy is wanted" : "A girl is wanted")
		}
	}
}

// house_covers_cell: a mission house takes clicks on the ground it covers and,
// since its sprite rises above that ground, on the cells up to five rows behind
// its anchor and two cells to either side [A].
house_covers_cell :: proc(view: ^Map_View, house: Mission_House_Draw, cell_x, cell_y: int) -> (covers, on_ground: bool) {
	if house.element >= 0 && house.element < len(view.landscape.elements) {
		base := landscape_area(&view.landscape, view.landscape.elements[house.element].base_area)
		for run in base {
			for offset_x in run.x ..< run.x + run.count {
				x, y := footprint_cell(house.x, house.y, offset_x, run.row)
				if x == cell_x && y == cell_y { return true, true }
			}
		}
	}
	return cell_y <= house.y && cell_y >= house.y - 5 && abs(cell_x - house.x) <= 2, false
}

// job_workplace_at_cell names the player's workplace whose house is at a map
// cell. Any house whose ground covers the cell answers first: the player's
// workplace when it is one, otherwise nothing, so a click on another player's
// house never reaches a house behind it. Without such a house, the nearest of
// the player's houses whose sprite covers the cell answers. House draws and
// workplaces both come from the mission's placements, so they are matched by
// their cell.
job_workplace_at_cell :: proc(viewer: ^Viewer, player, cell_x, cell_y: int) -> int {
	session := &viewer.jobs.session
	workplace_of :: proc(session: ^Job_Session, house: Mission_House_Draw) -> int {
		for &place, i in session.workplaces {
			if place.x == house.x && place.y == house.y && place.destroyed == house.destroyed { return i }
		}
		return -1
	}
	best, best_distance := -1, max(int)
	for house in viewer.map_view.mission_houses {
		if house.destroyed { continue }
		covers, on_ground := house_covers_cell(&viewer.map_view, house, cell_x, cell_y)
		if !covers { continue }
		workplace := workplace_of(session, house)
		owned := workplace >= 0 && session.workplaces[workplace].player == player
		if on_ground { return owned ? workplace : -1 }
		if !owned { continue }
		distance := (cell_x - house.x) * (cell_x - house.x) + (cell_y - house.y) * (cell_y - house.y)
		if distance < best_distance { best, best_distance = workplace, distance }
	}
	return best
}

// viewer_pick carries out a left-click on the map while a command waits for its
// target. A target that does not fit keeps the command waiting, as the
// original does after its error sound.
viewer_pick :: proc(viewer: ^Viewer, pointer: rl.Vector2, window_width, window_height: i32) {
	jobs := &viewer.jobs
	settler := jobs.picking_settler
	view_width, view_height := game_view_size(viewer)
	layer := game_pointer_to_layer(pointer, int(window_width), int(window_height), view_width, view_height)
	cell_x, cell_y := map_view_cell_at_layer(&viewer.map_view, layer, &viewer.camera)
	switch jobs.picking {
	case .None:
	case .Walk:
		jobs.picking = .None
		if viewer_takes_walk_order(viewer) { _ = viewer_order_move(viewer, cell_x, cell_y) }
	case .Workplace:
		session := &jobs.session
		workplace := job_workplace_at_cell(viewer, session.settlers[settler].player, cell_x, cell_y)
		if workplace < 0 { job_notice(jobs, "Choose one of your houses"); return }
		// A builder sent into a damaged finished house repairs it (command 30
		// → 0x455253); into a site he works on it (Assign workplace).
		if job_is_builder(session.settlers[settler].jobs.job) && viewer.jobs.economy.active && construction_damaged(&viewer.jobs.economy.economy, session, workplace) {
			repaired, why := viewer_player_command(viewer, viewer_local_player(viewer), Command_Repair{settler = settler, workplace = workplace})
			if repaired {
				jobs.picking = .None
				job_notice(jobs, "Repairs %s", job_workplace_name(jobs, workplace))
			} else {
				job_notice(jobs, "Cannot repair: %v", why)
			}
			return
		}
		ok, reason := viewer_player_command(viewer, viewer_local_player(viewer), Command_Assign_Workplace{settler = settler, workplace = workplace})
		if reason == .Is_A_School {
			// A school with a seat for him opens its course list (Command_Enroll).
			if open_trade_window(jobs, .School, settler, workplace, pointer, window_width, window_height) {
				jobs.picking = .None
			} else {
				job_notice(jobs, "The school has nothing to teach a %s", job_name(jobs, session.settlers[settler].jobs.job))
			}
			return
		}
		if ok {
			jobs.picking = .None
			job_notice(jobs, "Works at %s", job_workplace_name(jobs, workplace))
		} else {
			job_notice(jobs, "Cannot work there: %v", reason)
		}
	case .Trade_Post:
		// One of the player's stores, not already one of his posts (0x43267a
		// mode 3 sub 3); anything else keeps the picking.
		session := &jobs.session
		workplace := job_workplace_at_cell(viewer, session.settlers[settler].player, cell_x, cell_y)
		if workplace < 0 { job_notice(jobs, "Choose one of your stores"); return }
		ok, reason := viewer_player_command(viewer, viewer_local_player(viewer), Command_Assign_Post{settler = settler, slot = jobs.picking_post, workplace = workplace})
		if ok {
			jobs.picking = .None
			job_notice(jobs, "Trading post %d: %s", jobs.picking_post + 1, job_workplace_name(jobs, workplace))
		} else {
			job_notice(jobs, "Cannot trade there: %v", reason)
		}
	case .Eat:
		// A cell he may walk to (mode 13); a refused cell keeps the picking.
		if ok, reason := viewer_player_command(viewer, viewer_local_player(viewer), Command_Eat{settler = settler, x = cell_x, y = cell_y}); ok {
			jobs.picking = .None
		} else {
			job_notice(jobs, "Cannot eat there: %v", reason)
		}
	case .Home:
		session := &jobs.session
		home := job_workplace_at_cell(viewer, session.settlers[settler].player, cell_x, cell_y)
		if home < 0 { job_notice(jobs, "Choose one of your dwellings"); return }
		if ok, reason := viewer_player_command(viewer, viewer_local_player(viewer), Command_Assign_Home{settler = settler, home = home}); ok {
			jobs.picking = .None
			job_notice(jobs, "Lives at %s", job_workplace_name(jobs, home))
		} else {
			job_notice(jobs, "Cannot live there: %v", reason)
		}
	}
}

// viewer_centre_on_settler scrolls the main view so the settler's point, 16
// pixels above his feet, is in the middle of what the window shows (0x44ce24).
// It takes the point he is drawn at, so a followed walker stays put on screen.
viewer_centre_on_settler :: proc(viewer: ^Viewer, draw_index: int) {
	if draw_index < 0 || draw_index >= len(viewer.map_view.mission_creature_draws) { return }
	world_x, world_y := creature_draw_position(&viewer.map_view, draw_index)
	viewer_centre_on_world(viewer, world_x, world_y - 16)
}

viewer_centre_on_world :: proc(viewer: ^Viewer, world_x, world_y: f32) {
	view := viewer_camera_view(viewer)
	zoom := viewer.camera.zoom
	viewer.camera.x = view.x + view.width / 2 - world_x * zoom
	viewer.camera.y = view.y + view.height / 2 - world_y * zoom - MAP_VIEW_OFFSET_Y
	map_width, map_height := map_world_size(&viewer.map_view)
	map_clamp_camera_to(&viewer.camera, view, map_width, map_height)
}

settler_draw_index :: proc(viewer: ^Viewer, settler: int) -> int {
	source := viewer.jobs.session.settlers[settler].source
	for draw, i in viewer.map_view.mission_creature_draws { if draw.source == source { return i } }
	return -1
}

press_settler_button :: proc(viewer: ^Viewer, settler: int, id: Settler_Button) {
	jobs := &viewer.jobs
	entry := &jobs.session.settlers[settler]
	bonus :: proc(viewer: ^Viewer, settler: int, characteristic: Characteristic) {
		_, _ = viewer_player_command(viewer, viewer_local_player(viewer), Command_Spend_Bonus{settler = settler, characteristic = characteristic})
	}
	switch id {
	case .Close: viewer.selected_creature = -1
	case .Bonus_Strength: bonus(viewer, settler, .Strength)
	case .Bonus_Stamina: bonus(viewer, settler, .Stamina)
	case .Bonus_Rhetoric: bonus(viewer, settler, .Rhetoric)
	case .Bonus_Piety: bonus(viewer, settler, .Piety)
	case .Jump_To_Settler: viewer_centre_on_settler(viewer, settler_draw_index(viewer, settler))
	case .Jump_To_Workplace:
		if entry.workplace >= 0 {
			place := &jobs.session.workplaces[entry.workplace]
			world := map_cell_world(&viewer.map_view, place.x, place.y)
			viewer_centre_on_world(viewer, f32(world.x), f32(world.y))
		}
	case .Follow:
		jobs.follow = !jobs.follow
		jobs.follow_settler = settler
	}
}

// Game_Pointer is one frame of mouse input in window pixels.
Game_Pointer :: struct {
	position:     rl.Vector2,
	left_pressed: bool,
	left_down:    bool,
	wheel:        f32,
	// A Shift key is held: the storage window's buttons step by 10 (0x44b196).
	shift:        bool,
}

// settler_gui_pointer gives the pointer to the open trade window, the ring and
// the settler window, in that order, and reports whether one of them took it.
// A left-click off the ring closes it and goes on to whatever is below.
settler_gui_pointer :: proc(viewer: ^Viewer, pointer: Game_Pointer, screen_width, screen_height: i32) -> bool {
	jobs := &viewer.jobs
	scale := ingame_gui_scale(screen_height)
	position := pointer.position
	if jobs.trade.open {
		trade := &jobs.trade
		if trade.dragging {
			if pointer.left_down {
				trade.origin = trade_window_clamp(position - trade.drag_offset, screen_width, screen_height, scale)
				return true
			}
			trade.dragging = false
		}
		origin := trade.origin
		if panel_hit(origin, scale, 0, 0, TRADE_WINDOW_WIDTH, TRADE_WINDOW_HEIGHT, position) {
			count := len(jobs.options)
			scrolls := count > TRADE_VISIBLE_ROWS
			if pointer.wheel != 0 && scrolls {
				trade.first = trade_list_clamp_first(trade.first + (pointer.wheel > 0 ? -TRADE_SCROLL_ROWS : TRADE_SCROLL_ROWS), count)
			}
			if pointer.left_pressed {
				b := TRADE_MOVE_BUTTON
				c := TRADE_CLOSE_BUTTON
				switch {
				case panel_hit(origin, scale, c[0], c[1], c[2], c[3], position):
					trade.open = false
				case panel_hit(origin, scale, b[0], b[1], b[2], b[3], position):
					trade.dragging = true
					trade.drag_offset = position - origin
				case scrolls && panel_hit(origin, scale, TRADE_ARROW_UP[0] - 8, TRADE_ARROW_UP[1] - 8, 16, 16, position):
					trade.first = trade_list_clamp_first(trade.first - TRADE_SCROLL_ROWS, count)
				case scrolls && panel_hit(origin, scale, TRADE_ARROW_DOWN[0] - 8, TRADE_ARROW_DOWN[1] - 8, 16, 16, position):
					trade.first = trade_list_clamp_first(trade.first + TRADE_SCROLL_ROWS, count)
				case:
					if row, ok := trade_list_row_at(origin, scale, trade.first, count, position); ok { choose_trade_row(viewer, row) }
				}
			}
			return true
		}
	}
	if jobs.ring.open {
		commands, count := job_ring_commands(jobs, jobs.ring.settler)
		if index, ok := ring_coin_at(count, jobs.ring.centre, scale, position); ok {
			if pointer.left_pressed { run_ring_command(viewer, commands[index], position, screen_width, screen_height) }
			return true
		}
		if pointer.left_pressed { jobs.ring.open = false }
	}
	selected := viewer_selected_settler(viewer)
	if selected < 0 { return false }
	entry := &jobs.session.settlers[selected]
	class := settler_class(&jobs.session.book, entry.jobs.job)
	origin := settler_window_origin(class, screen_width, screen_height, scale)
	if !panel_hit(origin, scale, 0, 0, SETTLER_WINDOW_WIDTH, settler_window_height(class), position) { return false }
	if pointer.left_pressed {
		list := settler_window_buttons(class, entry.workplace >= 0)
		for button in list.buttons[:list.count] {
			if panel_hit(origin, scale, button.x, button.y, button.w, button.h, position) { press_settler_button(viewer, selected, button.id); break }
		}
	}
	return true
}

// Drawing.

button_state :: proc(jobs: ^Job_View, hit: bool) -> Ingame_Button_State {
	if !hit { return .Normal }
	return jobs.pointer_down ? .Pressed : .Hover
}

// Ingame_Lines writes a window's info lines (0x451e28, 0x451f7b): style 1, 12
// pixels apart, wrapped at the panel's width less 20 with each continuation
// line starting at the left edge again. The house windows write their name
// the same way.
Ingame_Lines :: struct {
	left, right: int,
	y:           int,
}

draw_ingame_line :: proc(gui: ^Ingame_Gui, origin: rl.Vector2, scale: i32, lines: ^Ingame_Lines, text: string) {
	space := ingame_text_width(gui, .Small, " ")
	pen := lines.left
	start := 0
	for start < len(text) {
		end := start
		for end < len(text) && text[end] != ' ' { end += 1 }
		word := text[start:end]
		width := ingame_text_width(gui, .Small, word)
		if pen > lines.left && pen + width > lines.right {
			lines.y += INGAME_ROW
			pen = lines.left
		}
		pen = draw_ingame_text(gui, .Small, .White, origin, pen, lines.y, word, scale)
		for end < len(text) && text[end] == ' ' { pen += space; end += 1 }
		start = end
	}
	lines.y += INGAME_ROW
}

// prepare_settler_gui renders the selected settler's live view into its small
// target, outside any other target. The view is the world at half scale around
// him, his draw point 8 px below the middle, so his heart stays inside it: the
// original's live view shows him and his heart at half size, the heart's
// top-left at about (22, 14) in a man's 52x66 view (measured from five
// screenshots, not traced in code).
prepare_settler_gui :: proc(viewer: ^Viewer, time: f64) {
	jobs := &viewer.jobs
	selected := viewer_selected_settler(viewer)
	if selected < 0 || jobs.chart || !job_gui_ready(viewer) { return }
	draw_index := viewer.selected_creature
	class := settler_class(&jobs.session.book, jobs.session.settlers[selected].jobs.job)
	width: i32 = 52
	height: i32 = class == .Man || class == .Soldier ? 66 : 58
	world_x, world_y := creature_draw_position(&viewer.map_view, draw_index)
	render_mini_view(viewer, width, height, rl.Vector2{world_x, world_y - 16}, time)
}

// render_mini_view renders a window's live view into the shared small target:
// the world at half scale with `centre` in the middle, as the original centres
// it on the point 0x44ce24 picks (a settler 16 pixels above his feet, a house
// two rows above its cell). Sprites and the heart are point-filtered, so the
// half scale drops every other pixel rather than blurring.
render_mini_view :: proc(viewer: ^Viewer, width, height: i32, centre: rl.Vector2, time: f64) {
	jobs := &viewer.jobs
	if jobs.mini_view.id == 0 || jobs.mini_view.texture.width != width || jobs.mini_view.texture.height != height {
		if jobs.mini_view.id != 0 { rl.UnloadRenderTexture(jobs.mini_view) }
		jobs.mini_view = rl.LoadRenderTexture(width, height)
		rl.SetTextureFilter(jobs.mini_view.texture, .POINT)
	}
	zoom :: 0.5
	camera := Map_Camera{
		x    = f32(width) / 2 - centre.x * zoom,
		y    = f32(height) / 2 - centre.y * zoom - MAP_VIEW_OFFSET_Y,
		zoom = zoom,
	}
	// The live view culls to its own small target and draws from its own list of
	// visible objects, rebuilt each time (it is a handful), so the main view's
	// cached list survives.
	view := &viewer.map_view
	main_draws, main_camera, main_valid, main_cull := view.visible_draws, view.visible_camera, view.visible_valid, view.visible_cull
	view.visible_draws, view.visible_valid = jobs.mini_draws, false
	saved_cull := map_cull_rect
	map_cull_rect = {0, 0, f32(width), f32(height)}
	rl.BeginTextureMode(jobs.mini_view)
	rl.ClearBackground(rl.BLACK)
	draw_map_terrain(view, &viewer.assets, &camera)
	draw_map_world(view, &viewer.assets, &camera, time)
	rl.EndTextureMode()
	map_cull_rect = saved_cull
	jobs.mini_draws = view.visible_draws
	view.visible_draws, view.visible_camera, view.visible_valid, view.visible_cull = main_draws, main_camera, main_valid, main_cull
}

// settler_window_view_settler is the settler whose window's live view lies
// under the pointer, -1 for none.
settler_window_view_settler :: proc(viewer: ^Viewer, pointer: rl.Vector2, screen_width, screen_height: i32) -> int {
	jobs := &viewer.jobs
	settler := viewer_selected_settler(viewer)
	if settler < 0 || jobs.chart || !job_gui_ready(viewer) { return -1 }
	class := settler_class(&jobs.session.book, jobs.session.settlers[settler].jobs.job)
	man := class == .Man || class == .Soldier
	scale := ingame_gui_scale(screen_height)
	origin := settler_window_origin(class, screen_width, screen_height, scale)
	// The bevelled box draw_settler_window draws the view in.
	if panel_hit(origin, scale, 26, man ? 24 : 25, 54, man ? 68 : 60, pointer) { return settler }
	return -1
}

draw_settler_window :: proc(viewer: ^Viewer, settler: int, screen_width, screen_height: i32) {
	jobs := &viewer.jobs
	gui := &jobs.gui
	assets := &viewer.assets
	session := &jobs.session
	book := &session.book
	entry := &session.settlers[settler]
	settler_jobs := &entry.jobs
	class := settler_class(book, settler_jobs.job)
	man := class == .Man || class == .Soldier
	scale := ingame_gui_scale(screen_height)
	origin := settler_window_origin(class, screen_width, screen_height, scale)
	s := f32(scale)
	draw_ingame_sprite(gui, assets, man ? SETTLER_MAN_SPRITE : SETTLER_OTHER_SPRITE, origin, 0, 0, scale)

	// Live view, in a one-pixel bevel.
	draw_ingame_bevel(gui, origin, 26, man ? 24 : 25, 54, man ? 68 : 60, scale)
	if jobs.mini_view.id != 0 {
		texture := jobs.mini_view.texture
		top := man ? 25 : 26
		source := rl.Rectangle{0, 0, f32(texture.width), -f32(texture.height)}
		destination := rl.Rectangle{origin.x + 27 * s, origin.y + f32(top) * s, f32(texture.width) * s, f32(texture.height) * s}
		rl.DrawTexturePro(texture, source, destination, rl.Vector2{}, 0, rl.WHITE)
	}

	// Heart (his life, viewer_combat.odin), name and trade or type.
	colour := player_colour(viewer.map_view.player_colors, entry.player)
	// The faction colour, like the selection heart, not the original's 8-bit
	// remap (0x44d632).
	draw_ingame_faction_sprite(gui, assets, selection_heart_sprite(viewer_settler_heart_life(viewer, settler)), origin, 101, 35, scale, colour)
	name, named := job_settler_name(jobs, settler)
	if !named {
		switch class {
		case .Man, .Soldier: name = ingame_text(gui, .Misc, TEXT_MAN)
		case .Woman: name = ingame_text(gui, .Misc, TEXT_WOMAN)
		case .Child: name = ingame_text(gui, .Misc, TEXT_CHILD)
		}
	}
	_ = draw_ingame_text(gui, .Small, .White, origin, 110, 28, name, scale)
	_ = draw_ingame_text(gui, .Small, .White, origin, 94, 41, job_raw_name(jobs, settler_jobs.job), scale)

	// Status icons: k counts the shown icons, five to a row in a man's window.
	k := 0
	comfort := settler_home_comfort(viewer, entry)
	for icon in Status_Icon {
		if icon not_in STATUS_ICONS_BY_CLASS[class] { continue }
		sprite := STATUS_ICON_SPRITES[icon][status_icon_lit(entry, icon, comfort) ? 0 : 1]
		if man {
			draw_ingame_sprite(gui, assets, sprite, origin, 108 + 16 * (k % 5), k < 5 ? 71 : 87, scale)
		} else {
			draw_ingame_sprite(gui, assets, sprite, origin, 97 + 16 * k + 7, 76, scale)
		}
		k += 1
	}

	if man {
		// Education: a student's course, or the way to the job his job educates;
		// any other man's bar (a master's, the civilian's) is filled in one colour.
		// Soldiers have none (0x44e3f0).
		job_type, typed := job_type_for(book, settler_jobs.job)
		switch {
		case class == .Soldier:
		case settler_jobs.studying: draw_ingame_bar(gui, origin, 94, 54, 51, 5, study_percent(settler_jobs), scale)
		case typed && job_type.has_educates: draw_ingame_bar(gui, origin, 94, 54, 51, 5, education_percent(settler_jobs), scale)
		case: draw_ingame_bar(gui, origin, 94, 54, 51, 5, 100, scale, solid = true)
		}

		lines := Ingame_Lines{left = 27, right = SETTLER_WINDOW_WIDTH - 20, y = 97}
		if settler_jobs.studying && settler_jobs.study_job != settler_jobs.job {
			draw_ingame_line(gui, origin, scale, &lines, fmt.tprintf(ingame_text(gui, .Misc, TEXT_WANTS_TO_BE), job_name(jobs, settler_jobs.study_job)))
		}
		if class == .Man && entry.workplace < 0 && settler_jobs.job != JOB_SCOUT && settler_jobs.job != JOB_MERCHANT {
			draw_ingame_line(gui, origin, scale, &lines, ingame_text(gui, .Misc, TEXT_NOTHING_TO_DO))
		}

		// Diplomas: a header and a row per master certificate, in job order.
		row := 0
		for job in 0 ..= MAX_JOB_NUMBER {
			if !job_set_has(settler_jobs.certificates, job) || !job_is_master(book, job) { continue }
			if row == 0 {
				_ = draw_ingame_text(gui, .Small, .White, origin, 24 + 3, 175 + 1, ingame_text(gui, .Misc, TEXT_DIPLOMAS), scale)
				row = 1
			}
			// The box shows four rows; it does not scroll here.
			if row * INGAME_ROW + INGAME_ROW > 56 { break }
			text := fmt.tprintf(ingame_text(gui, .Misc, TEXT_DIPLOMA_ROW), job_raw_name(jobs, job))
			_ = draw_ingame_text(gui, .Small, .White, origin, 24 + 3, 175 + row * INGAME_ROW + 1, text, scale)
			row += 1
		}

		// Needs rows: label (dim when his level does not use the need), bar (the
		// need's value, needs.odin), the row's status icons, points spent and the
		// "+" button.
		needs := job_needs(book, settler_jobs.job)
		for y, characteristic in NEED_ROWS_Y {
			need := NEED_FOR_ROW[characteristic]
			active := need in needs
			label := ingame_text(gui, .Misc, TEXT_NEED_FIRST + int(characteristic))
			_ = draw_ingame_text(gui, .Small, active ? .White : .Dim, origin, 24, y - 2, label, scale)
			draw_ingame_bar(gui, origin, 22, y + 10, 48, 5, settler_need_percent(viewer, entry, need), scale)
			for icon, i in NEED_ICONS[characteristic] {
				if shown, ok := icon.?; ok {
					sprite := STATUS_ICON_SPRITES[shown][status_icon_lit(entry, shown, comfort) ? 0 : 1]
					draw_ingame_sprite(gui, assets, sprite, origin, 105 + 18 * i, y + 7, scale)
				}
			}
			for i in 0 ..< MAX_CHARACTERISTIC {
				draw_ingame_sprite(gui, assets, i < settler_jobs.characteristics[characteristic] ? 286 : 287, origin, 134 + 3 * i, y + 5, scale)
			}
		}
		if settler_jobs.bonus_points > 0 {
			label := ingame_text(gui, .Misc_2, TEXT_POINTS_AVAILABLE)
			_ = draw_ingame_text(gui, .Small, .White, origin, 22, 334, label, scale)
			x := ingame_text_width(gui, .Small, label) + 22
			for i in 0 ..< settler_jobs.bonus_points { draw_ingame_sprite(gui, assets, 286, origin, x + 3 * i, 337, scale) }
		} else {
			_ = draw_ingame_text(gui, .Small, .White, origin, 22, 334, ingame_text(gui, .Misc_2, TEXT_NO_POINTS), scale)
		}
	} else {
		// Food and sleep.
		labels := [2]int{TEXT_NEED_FIRST, TEXT_NEED_FIRST + 1}
		shown_needs := [2]Need{.Food, .Sleep}
		for text, i in labels {
			y := 176 + 12 * i
			_ = draw_ingame_text(gui, .Small, .White, origin, 40, y - 2, ingame_text(gui, .Misc, text), scale)
			draw_ingame_bar(gui, origin, 100, y, 68, 7, settler_need_percent(viewer, entry, shown_needs[i]), scale)
		}
	}

	list := settler_window_buttons(class, entry.workplace >= 0)
	for button in list.buttons[:list.count] {
		hit := panel_hit(origin, scale, button.x, button.y, button.w, button.h, jobs.last_pointer)
		state := button_state(jobs, hit)
		if button.id == .Follow && jobs.follow { state = .Pressed }
		draw_ingame_button(gui, assets, button.sprite, origin, button.x, button.y, button.w, button.h, scale, button.kind, state)
	}
}

draw_settler_ring :: proc(viewer: ^Viewer, screen_height: i32) {
	jobs := &viewer.jobs
	scale := ingame_gui_scale(screen_height)
	commands, count := job_ring_commands(jobs, jobs.ring.settler)
	hovered, _ := ring_coin_at(count, jobs.ring.centre, scale, jobs.last_pointer)
	for i in 0 ..< count {
		rect := ring_coin_rect(i, jobs.ring.centre, scale)
		art := RING_COMMAND_ART[commands[i]]
		draw_ingame_button(&jobs.gui, &viewer.assets, art.sprite, rl.Vector2{rect.x, rect.y}, 0, 0, RING_COIN, RING_COIN, scale, art.kind, button_state(jobs, i == hovered))
	}
}

draw_trade_window :: proc(viewer: ^Viewer, screen_height: i32) {
	jobs := &viewer.jobs
	gui := &jobs.gui
	assets := &viewer.assets
	trade := &jobs.trade
	scale := ingame_gui_scale(screen_height)
	origin := trade.origin
	pointer := jobs.last_pointer
	draw_ingame_sprite(gui, assets, TRADE_WINDOW_SPRITE, origin, 0, 0, scale)
	b := TRADE_MOVE_BUTTON
	c := TRADE_CLOSE_BUTTON
	draw_ingame_button(gui, assets, 152, origin, b[0], b[1], b[2], b[3], scale, .Small, trade.dragging ? .Pressed : button_state(jobs, panel_hit(origin, scale, b[0], b[1], b[2], b[3], pointer)))
	draw_ingame_button(gui, assets, 122, origin, c[0], c[1], c[2], c[3], scale, .Small, button_state(jobs, panel_hit(origin, scale, c[0], c[1], c[2], c[3], pointer)))
	count := len(jobs.options)
	trade.first = trade_list_clamp_first(trade.first, count)
	width := trade_list_row_width(count)
	hovered, on_row := trade_list_row_at(origin, scale, trade.first, count, pointer)
	for row in trade.first ..< min(count, trade.first + TRADE_VISIBLE_ROWS) {
		option := jobs.options[row]
		y := TRADE_LIST_Y + (row - trade.first) * INGAME_ROW
		text := trade_row_text(option.depth, job_raw_name(jobs, option.job))
		_ = draw_ingame_text(gui, .Small, option.current ? .Gold : .White, origin, TRADE_LIST_X + 3, y + 1, text, scale)
		// The list opens with no row selected (orig-74): the pointer's row alone is outlined.
		if on_row && row == hovered { draw_ingame_outline(origin, TRADE_LIST_X, y, width, INGAME_ROW, scale, gui.palette[INGAME_HOVER_OUTLINE_INDEX]) }
	}
	if count > TRADE_VISIBLE_ROWS {
		up, down := TRADE_ARROW_UP, TRADE_ARROW_DOWN
		for arrow, i in ([2][2]int{up, down}) {
			sprite := i == 0 ? 170 : 171
			state := button_state(jobs, panel_hit(origin, scale, arrow[0] - 8, arrow[1] - 8, 16, 16, pointer))
			draw_ingame_sprite(gui, assets, sprite, origin, arrow[0], arrow[1], scale, "", true)
			draw_ingame_sprite(gui, assets, sprite, origin, arrow[0], arrow[1], scale, ingame_button_remap(.Yellow, state))
		}
	}
}

// draw_picking_hint writes the waiting command's hint under the pointer in the
// tooltip style (style 6), one line below the tooltip's place at mouse y+25,
// kept on the screen as the tooltip is.
draw_picking_hint :: proc(viewer: ^Viewer, screen_width, screen_height: i32) {
	jobs := &viewer.jobs
	gui := &jobs.gui
	hint := TEXT_CHOOSE_WORKPLACE
	#partial switch jobs.picking {
	case .Walk: hint = TEXT_SEND_TO
	case .Trade_Post: hint = TEXT_CHOOSE_STOCK
	// lib0 397 "Choose a home", 412 "Choose a place to search for food".
	case .Home: hint = 397
	case .Eat: hint = 412
	}
	draw_pointer_hint(viewer, ingame_text(gui, .Misc, hint), screen_width, screen_height)
}

// draw_pointer_hint writes one line under the pointer in the tooltip style
// (style 6), one line below the tooltip's place at mouse y+25, kept on the
// screen as the tooltip is (the waiting command's and the road tool's hints).
draw_pointer_hint :: proc(viewer: ^Viewer, text: string, screen_width, screen_height: i32) {
	jobs := &viewer.jobs
	gui := &jobs.gui
	scale := ingame_gui_scale(screen_height)
	width := ingame_text_width(gui, .Medium, text)
	s := f32(scale)
	origin := rl.Vector2{jobs.last_pointer.x - f32(3 + width / 2) * s, jobs.last_pointer.y + 25 * s}
	origin.x = clamp(origin.x, 0, max(f32(screen_width) - f32(width + 6) * s, 0))
	origin.y = clamp(origin.y, -18 * s, max(f32(screen_height) - 34 * s, -18 * s))
	draw_ingame_rect(origin, 0, 18, width + 6, 16, scale, rl.Color{0, 0, 0, 160})
	_ = draw_ingame_text(gui, .Medium, .White, origin, 3, 20, text, scale)
}

// draw_settler_gui draws the settler window, the ring, the trade window and the
// picking hint over the mission, in window space.
draw_settler_gui :: proc(viewer: ^Viewer, screen_width, screen_height: i32) {
	jobs := &viewer.jobs
	if !ensure_ingame_gui(&jobs.gui, &viewer.assets) { return }
	if selected := viewer_selected_settler(viewer); selected >= 0 { draw_settler_window(viewer, selected, screen_width, screen_height) }
	if jobs.ring.open { draw_settler_ring(viewer, screen_height) }
	if jobs.trade.open { draw_trade_window(viewer, screen_height) }
	if jobs.picking != .None { draw_picking_hint(viewer, screen_width, screen_height) }
	if jobs.build.open || jobs.build.placing { draw_build_gui(viewer, screen_width, screen_height) }
	if jobs.build.has_waiting { draw_waiting_window(viewer, screen_width, screen_height) }
	if jobs.road.active { draw_road_tool_hint(viewer, screen_width, screen_height) }
	if jobs.road.has_marker { draw_road_marker_window(viewer, screen_width, screen_height) }
}
