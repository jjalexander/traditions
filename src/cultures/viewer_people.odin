package cultures

import "core:fmt"
import "core:slice"
import "core:strings"
import rl "vendor:raylib"

// The people list: the People [F7] toggle of the HUD bar (viewer_hud.odin)
// shows, in the window's top-right corner, one faction's living people, one
// row each: name, trade, workplace, what he is doing, food, sleep and life in
// percent. It follows the original's list of characters (F7, manual 14.2.9,
// research/survey/manual-rules.md) in its own HUD look, with a faction
// chooser added (the user's request: "a filterable list of the people of a
// faction"). Hidden when a mission starts. The filters combine, green when on
// and red when off:
// - the faction: one chip per faction still in the game (the local player's
//   first shown);
// - the type: men, women, children, soldiers, each shown while its chip is on;
// - the trade: a click on a row's trade keeps that trade, trainees and masters
//   alike (by its shown name); the trade chip's x clears it;
// - the defects, each keeping only those who have it: single (a grown man or
//   woman, no soldier, without a spouse), unemployed (a man without a trade or
//   without a workplace, manual 14.2.9.4.2), homeless (grown, no home), hungry
//   (food under the needs' hungry_below, as the original's filter, research/
//   needs/spec_needs.md), childless (a woman without a child) and bonus points
//   (some to spend).
// Rows are sorted by name; the wheel or the scrollbar scrolls them. A click
// elsewhere on a row selects the person, closes the list and centres the view
// on him, as the original does. The master-certificate list is not made.

People_Defect :: enum u8 {
	Single,
	Unemployed,
	Homeless,
	Hungry,
	Childless,
	Bonus,
}

PEOPLE_DEFECT_LABELS :: [People_Defect]string {
	.Single     = "Single",
	.Unemployed = "Unemployed",
	.Homeless   = "Homeless",
	.Hungry     = "Hungry",
	.Childless  = "Childless",
	.Bonus      = "Bonus points",
}

PEOPLE_TYPE_ORDER :: [4]Settler_Class{.Man, .Woman, .Child, .Soldier}
PEOPLE_TYPE_LABELS :: [Settler_Class]string {
	.Man     = "Men",
	.Soldier = "Soldiers",
	.Woman   = "Women",
	.Child   = "Children",
}

// Rows drawn at most, however tall the window.
PEOPLE_MAX_VISIBLE :: 60
PEOPLE_CHIP_PADDING :: 5
PEOPLE_CHIP_GAP :: 4
PEOPLE_CHIP_ON :: rl.Color{40, 90, 40, 220}
PEOPLE_CHIP_OFF :: rl.Color{90, 30, 30, 200}
PEOPLE_COLUMNS :: 7
PEOPLE_HEADERS :: [PEOPLE_COLUMNS]cstring{"Name", "Trade", "Workplace", "Doing", "Food", "Sleep", "Life"}
// The first four columns are text, left-aligned; the rest numbers, right-aligned.
PEOPLE_TEXT_COLUMNS :: 4

// People_Hit is a drawn row, for the pointer: the whole row and its trade cell.
People_Hit :: struct {
	rect, trade:  rl.Rectangle,
	settler, job: int,
}

// People_List is the list's filters and scroll position and, from its last
// draw, where its parts lay (people_pointer). The zero value is the default:
// the first faction found, every type, no trade, no defect.
People_List :: struct {
	player:     int,
	has_player: bool,
	types_off:  bit_set[Settler_Class],
	defects:    bit_set[People_Defect],
	// A job whose trade (its shown name) the list keeps, while has_trade.
	trade:      int,
	has_trade:  bool,
	first:      int,
	rect:       rl.Rectangle,
	track:      rl.Rectangle,
	rows:       int,
	visible:    int,
	factions:   [MAX_JOB_PLAYERS]rl.Rectangle,
	types:      [Settler_Class]rl.Rectangle,
	defect_chips: [People_Defect]rl.Rectangle,
	trade_chip: rl.Rectangle,
	hits:       [PEOPLE_MAX_VISIBLE]People_Hit,
	hit_count:  int,
}

// People_Row is one person as the list shows him.
People_Row :: struct {
	settler, job:                  int,
	class:                         Settler_Class,
	name, trade, workplace, doing: string,
	food, sleep, life:             int,
	defects:                       bit_set[People_Defect],
}

// people_rows: every living person of the player, sorted by name.
people_rows :: proc(viewer: ^Viewer, player: int) -> []People_Row {
	jobs := &viewer.jobs
	session := &jobs.session
	book := &session.book
	economy: ^Economy = jobs.economy.active ? &jobs.economy.economy : nil
	defaults := needs_default_config()
	config := economy != nil ? &economy.needs.config : &defaults
	rows := make([dynamic]People_Row, 0, 64, context.temp_allocator)
	for &entry, i in session.settlers {
		if entry.dead || entry.player != player { continue }
		job := entry.jobs.job
		row := People_Row{settler = i, job = job, class = settler_class(book, job)}
		name, named := job_settler_name(jobs, i)
		row.name = named ? name : fmt.tprintf("#%d", i)
		row.trade = job_name(jobs, job)
		if entry.workplace >= 0 && entry.workplace < len(session.workplaces) { row.workplace = job_workplace_name(jobs, entry.workplace) }
		row.doing = people_doing(viewer, economy, i, &entry)
		row.food = need_percent(config, &entry.needs, .Food)
		row.sleep = need_percent(config, &entry.needs, .Sleep)
		row.life = entry.life * 100 / SETTLER_FULL_LIFE
		adult := settler_is_adult(session, i)
		if adult && !entry.has_partner && row.class != .Soldier { row.defects += {.Single} }
		if row.class == .Man && (job == CIVILIAN_JOB || (entry.workplace < 0 && settler_takes_workplaces(book, job))) { row.defects += {.Unemployed} }
		if adult && !entry.has_home { row.defects += {.Homeless} }
		if entry.needs.tracked && entry.needs.food < config.hungry_below { row.defects += {.Hungry} }
		if row.class == .Woman && !entry.has_child { row.defects += {.Childless} }
		if entry.jobs.bonus_points > 0 { row.defects += {.Bonus} }
		append(&rows, row)
	}
	slice.sort_by(rows[:], proc(a, b: People_Row) -> bool {
		if a.name != b.name { return a.name < b.name }
		return a.settler < b.settler
	})
	return rows[:]
}

// people_doing: fighting, his errand (eat, sleep, barracks, ...), studying,
// working (he has a workplace) or idle.
people_doing :: proc(viewer: ^Viewer, economy: ^Economy, settler: int, entry: ^Job_Settler) -> string {
	combat := &viewer.jobs.combat
	if combat.active && settler < len(combat.state.fighters) {
		fighter := &combat.state.fighters[settler]
		if !fighter.dead && fighter.task != .None { return "fighting" }
	}
	if economy != nil && economy.has_world && settler < len(economy.walker_of_settler) {
		if index := economy.walker_of_settler[settler]; index >= 0 && index < len(economy.pool.walkers) {
			if need := economy.pool.walkers[index].task.need; need != .None {
				return strings.to_lower(fmt.tprintf("%v", need), context.temp_allocator)
			}
		}
	}
	if entry.jobs.studying { return "studying" }
	if entry.workplace >= 0 { return "working" }
	return "idle"
}

// people_faction: the faction listed, the one picked while it is in the game,
// else the local player's, else the first one in the game; -1 for none.
people_faction :: proc(viewer: ^Viewer, present: [MAX_JOB_PLAYERS]bool) -> int {
	list := &viewer.people
	if list.has_player && list.player >= 0 && list.player < MAX_JOB_PLAYERS && present[list.player] { return list.player }
	local := viewer_local_player(viewer)
	if local >= 0 && local < MAX_JOB_PLAYERS && present[local] { return local }
	for p in 0 ..< MAX_JOB_PLAYERS { if present[p] { return p } }
	return -1
}

people_chip_width :: proc(text: cstring, swatch := false) -> i32 {
	width := rl.MeasureText(text, HUD_PANEL_TEXT_SIZE) + 2 * PEOPLE_CHIP_PADDING
	if swatch { width += HUD_PANEL_TEXT_SIZE - 4 + 4 }
	return width
}

// people_draw_chip draws a filter chip, green when on and red when off (a
// neutral one, `plain`, dark), and returns where it lies.
people_draw_chip :: proc(x, y: i32, text: cstring, on: bool, swatch: Maybe(rl.Color) = nil, plain := false) -> rl.Rectangle {
	size := i32(HUD_PANEL_TEXT_SIZE)
	height := size + 2 * 2
	_, has_swatch := swatch.?
	rect := rl.Rectangle{f32(x), f32(y), f32(people_chip_width(text, has_swatch)), f32(height)}
	fill := plain ? rl.Color{0, 0, 0, 150} : (on ? PEOPLE_CHIP_ON : PEOPLE_CHIP_OFF)
	rl.DrawRectangleRec(rect, fill)
	rl.DrawRectangleLinesEx(rect, 1, on ? rl.LIME : rl.GRAY)
	tx := x + PEOPLE_CHIP_PADDING
	if colour, ok := swatch.?; ok {
		hud_draw_swatch(tx, y + 2, colour)
		tx += size - 4 + 4
	}
	rl.DrawText(text, tx, y + 2, size, on || plain ? rl.RAYWHITE : rl.LIGHTGRAY)
	return rect
}

// draw_people_panel draws the list with its right edge at `right`, from y0
// down, at most `max_height` tall; nothing without a faction in the game.
draw_people_panel :: proc(viewer: ^Viewer, right, y0, max_height: i32) {
	list := &viewer.people
	list.rect, list.track, list.trade_chip = {}, {}, {}
	list.factions, list.types, list.defect_chips = {}, {}, {}
	list.hit_count = 0
	present := game_api_present(&viewer.jobs.session)
	player := people_faction(viewer, present)
	if player < 0 { return }
	all := people_rows(viewer, player)
	trade_name := list.has_trade ? job_name(&viewer.jobs, list.trade) : ""
	type_counts: [Settler_Class]int
	defect_counts: [People_Defect]int
	rows := make([dynamic]People_Row, 0, len(all), context.temp_allocator)
	for &row in all {
		type_counts[row.class] += 1
		for d in row.defects { defect_counts[d] += 1 }
		if row.class in list.types_off || row.defects & list.defects != list.defects { continue }
		if list.has_trade && row.trade != trade_name { continue }
		append(&rows, row)
	}

	size := i32(HUD_PANEL_TEXT_SIZE)
	padding := i32(HUD_PANEL_PADDING)
	line := size + 5
	chip_height := size + 4
	chip_gap := i32(PEOPLE_CHIP_GAP)
	gap := i32(14)

	// The chip rows' texts and widths.
	title := fmt.ctprintf("People %d/%d", len(rows), len(all))
	faction_labels: [MAX_JOB_PLAYERS]cstring
	row_a := rl.MeasureText(title, size) + 8
	for p in 0 ..< MAX_JOB_PLAYERS {
		if !present[p] { continue }
		faction_labels[p] = hud_player_label(viewer, p)
		row_a += people_chip_width(faction_labels[p], true) + chip_gap
	}
	type_labels: [Settler_Class]cstring
	type_names := PEOPLE_TYPE_LABELS
	row_b := i32(0)
	for class in PEOPLE_TYPE_ORDER {
		type_labels[class] = fmt.ctprintf("%s %d", type_names[class], type_counts[class])
		row_b += people_chip_width(type_labels[class]) + chip_gap
	}
	trade_label := list.has_trade ? fmt.ctprintf("Trade: %s  x", trade_name) : cstring("Trade: click a row's trade")
	row_b += 8 + people_chip_width(trade_label)
	defect_labels: [People_Defect]cstring
	defect_names := PEOPLE_DEFECT_LABELS
	row_c := i32(0)
	for d in People_Defect {
		defect_labels[d] = fmt.ctprintf("%s %d", defect_names[d], defect_counts[d])
		row_c += people_chip_width(defect_labels[d]) + chip_gap
	}

	// The table's columns, sized for every row so they keep their width while
	// it scrolls.
	headers := PEOPLE_HEADERS
	texts := make([][PEOPLE_COLUMNS]cstring, len(rows), context.temp_allocator)
	widths: [PEOPLE_COLUMNS]i32
	for header, c in headers { widths[c] = rl.MeasureText(header, size) }
	for &row, r in rows {
		texts[r] = {
			fmt.ctprintf("%s", row.name), fmt.ctprintf("%s", row.trade), fmt.ctprintf("%s", row.workplace), fmt.ctprintf("%s", row.doing),
			fmt.ctprintf("%d", row.food), fmt.ctprintf("%d", row.sleep), fmt.ctprintf("%d", row.life),
		}
		for text, c in texts[r] { widths[c] = max(widths[c], rl.MeasureText(text, size)) }
	}
	lefts: [PEOPLE_COLUMNS]i32
	table := i32(0)
	for w, c in widths {
		if c > 0 { table += gap }
		lefts[c] = table
		table += w
	}
	content := max(table, row_a - chip_gap, row_b, row_c - chip_gap)

	fixed := 2 * padding + 3 * chip_height + 2 * chip_gap + 6 + line
	visible := clamp(int((max_height - fixed) / line), 1, PEOPLE_MAX_VISIBLE)
	shown := min(visible, len(rows))
	list.rows, list.visible = len(rows), shown
	list.first = clamp(list.first, 0, max(len(rows) - shown, 0))
	bar := len(rows) > shown ? i32(HUD_SCROLLBAR_WIDTH) : 0
	width := 2 * padding + content + (bar > 0 ? 4 + bar : 0)
	height := fixed + line * i32(max(shown, 1))
	x0 := right - width
	rl.DrawRectangle(x0, y0, width, height, rl.Color{0, 0, 0, 170})
	list.rect = rl.Rectangle{f32(x0), f32(y0), f32(width), f32(height)}

	// The faction chips after the title.
	x, y := x0 + padding, y0 + padding
	rl.DrawText(title, x, y + 2, size, rl.LIGHTGRAY)
	cx := x + rl.MeasureText(title, size) + 8
	for p in 0 ..< MAX_JOB_PLAYERS {
		if !present[p] { continue }
		list.factions[p] = people_draw_chip(cx, y, faction_labels[p], p == player, hud_player_colour(viewer, p), plain = p != player)
		cx += i32(list.factions[p].width) + chip_gap
	}
	// The types and the trade.
	y += chip_height + chip_gap
	cx = x
	for class in PEOPLE_TYPE_ORDER {
		list.types[class] = people_draw_chip(cx, y, type_labels[class], class not_in list.types_off)
		cx += i32(list.types[class].width) + chip_gap
	}
	trade_chip := people_draw_chip(cx + 8 - chip_gap, y, trade_label, list.has_trade, plain = !list.has_trade)
	if list.has_trade { list.trade_chip = trade_chip }
	// The defects.
	y += chip_height + chip_gap
	cx = x
	for d in People_Defect {
		list.defect_chips[d] = people_draw_chip(cx, y, defect_labels[d], d in list.defects, plain = d not_in list.defects)
		cx += i32(list.defect_chips[d].width) + chip_gap
	}

	// The header and the rows.
	y += chip_height + 6
	header_colour := rl.LIGHTGRAY
	for header, c in headers {
		hx := x + lefts[c]
		if c >= PEOPLE_TEXT_COLUMNS { hx += widths[c] - rl.MeasureText(header, size) }
		rl.DrawText(header, hx, y, size, header_colour)
	}
	if len(rows) == 0 {
		rl.DrawText("nobody", x, y + line, size, rl.Color{140, 140, 140, 255})
		return
	}
	hover := rl.GetMousePosition()
	for r in list.first ..< list.first + shown {
		y += line
		row := &rows[r]
		rect := rl.Rectangle{f32(x0), f32(y - 2), f32(width - (bar > 0 ? 4 + bar : 0)), f32(line)}
		trade := rl.Rectangle{f32(x + lefts[1] - gap / 2), rect.y, f32(widths[1] + gap), rect.height}
		if rl.CheckCollisionPointRec(hover, rect) {
			rl.DrawRectangleRec(rect, rl.Color{255, 255, 255, 30})
			if rl.CheckCollisionPointRec(hover, trade) { rl.DrawRectangleLinesEx(trade, 1, rl.LIME) }
		}
		colour := .Hungry in row.defects ? rl.Color{255, 170, 120, 255} : rl.RAYWHITE
		for text, c in texts[r] {
			tx := x + lefts[c]
			if c >= PEOPLE_TEXT_COLUMNS { tx += widths[c] - rl.MeasureText(text, size) }
			rl.DrawText(text, tx, y, size, colour)
		}
		list.hits[list.hit_count] = People_Hit{rect = rect, trade = trade, settler = row.settler, job = row.job}
		list.hit_count += 1
	}
	if bar > 0 {
		track_y := y0 + fixed - padding
		track_height := line * i32(shown)
		list.track = rl.Rectangle{f32(x0 + width - padding - bar), f32(track_y), f32(bar), f32(track_height)}
		rl.DrawRectangleRec(list.track, rl.Color{60, 60, 60, 200})
		thumb_height := max(track_height * i32(shown) / i32(len(rows)), 12)
		thumb_y := track_y + (track_height - thumb_height) * i32(list.first) / i32(len(rows) - shown)
		rl.DrawRectangle(i32(list.track.x), thumb_y, bar, thumb_height, rl.LIGHTGRAY)
	}
}

// people_pointer reports whether the pointer is over the list shown (so the
// click and wheel do not reach the map) and acts on it: a chip's filter, a
// row's trade, a row (people_go_to), the wheel and the scrollbar.
people_pointer :: proc(viewer: ^Viewer, pointer: Game_Pointer) -> bool {
	list := &viewer.people
	if .People in viewer.hud_hidden || !rl.CheckCollisionPointRec(pointer.position, list.rect) { return false }
	at := pointer.position
	if pointer.left_pressed {
		for rect, p in list.factions {
			if !rl.CheckCollisionPointRec(at, rect) { continue }
			list.player, list.has_player, list.first = p, true, 0
			return true
		}
		for rect, class in list.types {
			if !rl.CheckCollisionPointRec(at, rect) { continue }
			list.types_off ~= {class}
			list.first = 0
			return true
		}
		for rect, d in list.defect_chips {
			if !rl.CheckCollisionPointRec(at, rect) { continue }
			list.defects ~= {d}
			list.first = 0
			return true
		}
		if rl.CheckCollisionPointRec(at, list.trade_chip) {
			list.has_trade, list.first = false, 0
			return true
		}
		for hit in list.hits[:list.hit_count] {
			if !rl.CheckCollisionPointRec(at, hit.rect) { continue }
			if rl.CheckCollisionPointRec(at, hit.trade) {
				list.trade, list.has_trade, list.first = hit.job, true, 0
			} else {
				people_go_to(viewer, hit.settler)
			}
			return true
		}
	}
	hidden_rows := list.rows - list.visible
	if hidden_rows > 0 {
		if pointer.wheel != 0 { list.first -= int(pointer.wheel) * HUD_SCROLL_ROWS }
		if pointer.left_down && rl.CheckCollisionPointRec(at, list.track) {
			t := (at.y - list.track.y) / list.track.height
			list.first = int(t * f32(hidden_rows) + 0.5)
		}
		list.first = clamp(list.first, 0, hidden_rows)
	}
	return true
}

// people_go_to selects the person, closes the list and centres the view on
// him (manual 14.2.9); on his cell when he has no draw.
people_go_to :: proc(viewer: ^Viewer, settler: int) {
	viewer.hud_hidden += {.People}
	if draw := settler_draw_index(viewer, settler); draw >= 0 {
		viewer_select_creature(viewer, draw)
		viewer_centre_on_settler(viewer, draw)
		return
	}
	economy: ^Economy = viewer.jobs.economy.active ? &viewer.jobs.economy.economy : nil
	x, y, _ := player_settler_cell(&viewer.jobs.session, economy, settler)
	world := map_cell_world(&viewer.map_view, x, y)
	viewer_centre_on_world(viewer, f32(world.x), f32(world.y))
}
