package cultures

import "core:fmt"
import rl "vendor:raylib"

// A minimal barracks section in the house window (docs/COMBAT.md "Barracks
// kit-out"). The original's barracks window (mode 10, 0x44ff38) was not laid
// out from captures, so the positions are [A]: right of the live view, a list
// of the recruits inside, then the rows the window offers the chosen recruit
// (barracks_offers), each a Command_Barracks. The first recruit is chosen
// until another row is clicked (House_Window.pupil).

// [A] The recruits' list and the offered rows, in window pixels.
BARRACKS_RECRUIT_LIST :: Ingame_List{x = 172, y = 48, w = 112, h = 72}
BARRACKS_OPTION_LIST :: Ingame_List{x = 172, y = 132, w = 112, h = 144}
// [A] The kit stock line under the people box's top.
BARRACKS_STOCK_Y :: 290

BARRACKS_OPTION_LABELS := [Barracks_Option]string{
	.Archer_1 = "Archer I", .Archer_2 = "Archer II", .Archer_3 = "Archer III",
	.Swordsman_1 = "Swordsman I", .Swordsman_2 = "Swordsman II", .Swordsman_3 = "Swordsman III",
	.Spearman_1 = "Spearman I", .Spearman_2 = "Spearman II", .Spearman_3 = "Spearman III",
	.Beer = "Support with beer", .Release = "Release", .Leave = "Leave barracks",
}

// barracks_recruits lists the player's recruits inside the barracks.
barracks_recruits :: proc(viewer: ^Viewer, workplace: int, list: ^[dynamic]int) {
	clear(list)
	jobs := &viewer.jobs
	if !jobs.economy.active || workplace < 0 { return }
	for &entry, i in jobs.session.settlers {
		if entry.dead || entry.player != viewer_local_player(viewer) { continue }
		if settler_in_barracks(&jobs.economy.economy, i, workplace) { append(list, i) }
	}
}

// barracks_chosen is the chosen recruit (the clicked one while he is inside,
// else the first), -1 for none.
barracks_chosen :: proc(window: ^House_Window, recruits: []int) -> int {
	if len(recruits) == 0 { return -1 }
	if window.has_pupil {
		for r in recruits { if r == window.pupil { return r } }
	}
	return recruits[0]
}

// barracks_rows lists the rows offered to the chosen recruit.
barracks_rows :: proc(viewer: ^Viewer, settler: int, rows: ^[dynamic]Barracks_Option) {
	clear(rows)
	if settler < 0 { return }
	config := &viewer.jobs.economy.economy.needs.config
	for option in Barracks_Option {
		if barracks_offers(&viewer.jobs.session, config, settler, option) { append(rows, option) }
	}
}

// barracks_gui_pointer takes a click on the section; true when it hit one.
barracks_gui_pointer :: proc(viewer: ^Viewer, workplace: int, origin: rl.Vector2, scale: i32, position: rl.Vector2) -> bool {
	jobs := &viewer.jobs
	recruits := make([dynamic]int, context.temp_allocator)
	barracks_recruits(viewer, workplace, &recruits)
	if row, ok := ingame_list_row_at(BARRACKS_RECRUIT_LIST, origin, scale, 0, len(recruits), position); ok {
		house_select_pupil(&jobs.house, recruits[row], true)
		return true
	}
	chosen := barracks_chosen(&jobs.house, recruits[:])
	rows := make([dynamic]Barracks_Option, context.temp_allocator)
	barracks_rows(viewer, chosen, &rows)
	if row, ok := ingame_list_row_at(BARRACKS_OPTION_LIST, origin, scale, 0, len(rows), position); ok {
		option := rows[row]
		done, reason := viewer_player_command(viewer, viewer_local_player(viewer), Command_Barracks{settler = chosen, workplace = workplace, option = int(option)})
		if done { job_notice(jobs, "%s: done", BARRACKS_OPTION_LABELS[option]) } else { job_notice(jobs, "%s: %v", BARRACKS_OPTION_LABELS[option], reason) }
		return true
	}
	return false
}

// draw_barracks_section draws the recruits, the chosen one's rows and the
// kit goods in the barracks' stock.
draw_barracks_section :: proc(viewer: ^Viewer, workplace: int, origin: rl.Vector2, scale: i32) {
	jobs := &viewer.jobs
	gui := &jobs.gui
	pointer := jobs.last_pointer
	recruits := make([dynamic]int, context.temp_allocator)
	barracks_recruits(viewer, workplace, &recruits)
	chosen := barracks_chosen(&jobs.house, recruits[:])
	list := BARRACKS_RECRUIT_LIST
	for settler, row in recruits {
		if row >= ingame_list_visible_rows(list) { break }
		y := list.y + row * INGAME_ROW
		_ = draw_ingame_text(gui, .Small, settler == chosen ? .Gold : .White, origin, list.x + 3, y + 1, job_name(jobs, jobs.session.settlers[settler].jobs.job), scale)
		if panel_hit(origin, scale, list.x, y, list.w, INGAME_ROW, pointer) { draw_ingame_outline(origin, list.x, y, list.w, INGAME_ROW, scale, gui.palette[INGAME_HOVER_OUTLINE_INDEX]) }
	}
	rows := make([dynamic]Barracks_Option, context.temp_allocator)
	barracks_rows(viewer, chosen, &rows)
	options := BARRACKS_OPTION_LIST
	for option, row in rows {
		if row >= ingame_list_visible_rows(options) { break }
		y := options.y + row * INGAME_ROW
		_ = draw_ingame_text(gui, .Small, .White, origin, options.x + 3, y + 1, BARRACKS_OPTION_LABELS[option], scale)
		if panel_hit(origin, scale, options.x, y, options.w, INGAME_ROW, pointer) { draw_ingame_outline(origin, options.x, y, options.w, INGAME_ROW, scale, gui.palette[INGAME_HOVER_OUTLINE_INDEX]) }
	}
	ve := &jobs.economy
	if !ve.active || workplace >= len(ve.economy.stocks) { return }
	stock := &ve.economy.stocks[workplace]
	goods := [?]int{GOOD_BOW, GOOD_TUNIC, GOOD_SWORD, GOOD_IRON_ARMOUR, GOOD_SPEAR, GOOD_LEATHER_ARMOUR, GOOD_GOLD, GOOD_BEER}
	line := ""
	for good in goods {
		if stock.capacity[good] == 0 { continue }
		line = fmt.tprintf("%s%s %d  ", line, good_name(&ve.goods, good), stock_units(stock, good))
	}
	_ = draw_ingame_text(gui, .Small, .White, origin, 30, BARRACKS_STOCK_Y, line, scale)
}
