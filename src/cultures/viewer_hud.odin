package cultures

import "core:fmt"
import rl "vendor:raylib"

// The game HUD (the user's request, not the original's): a bar of three
// toggles in the mission's top-left corner, Military, Civilians and Goods, and
// under it the panels they show, one row per faction still in the game:
// - Military (viewer_military.odin): soldiers by weapon and rank.
// - Civilians: the living people who are not soldiers, as men, women and
//   children (babies count as children), and their total.
// - Goods: every good a faction has stored in its houses (stores, workshops and
//   huts alike), one row per good (all of them, held or not, but Cadaver,
//   which belongs to no faction), one column per faction; the goods are in
//   their groups (Building, Food, ...: Good_Group, goods.odin), each
//   under a heading row.
// - Map: the minimap in the bottom-left corner (viewer_minimap.odin).
// - People: one faction's people, filtered, in the top-right corner
//   (viewer_people.odin).
// A click on a toggle, or its key (M, P, I, F10, F7), hides and shows its
// panel; all but People are shown when a mission starts (HUD_HIDDEN_AT_START).

Hud_Panel :: enum {
	Military,
	Civilians,
	Goods,
	Minimap,
	People,
}

HUD_PANEL_LABELS :: [Hud_Panel]cstring {
	.Military  = "Military [M]",
	.Civilians = "Civilians [P]",
	.Goods     = "Goods [I]",
	.Minimap   = "Map [F10]",
	.People    = "People [F7]",
}
HUD_PANEL_KEYS :: [Hud_Panel]rl.KeyboardKey {
	.Military  = .M,
	.Civilians = .P,
	.Goods     = .I,
	.Minimap   = .F10,
	.People    = .F7,
}
// The people list is long: opened when wanted (F7, as the original's list of
// characters).
HUD_HIDDEN_AT_START :: bit_set[Hud_Panel]{.People}

// The panels' text size: smaller than the notices', so the tables fit.
HUD_PANEL_TEXT_SIZE :: 16
HUD_PANEL_PADDING :: 6
HUD_PANEL_GAP :: 6
HUD_SCROLLBAR_WIDTH :: 12
// The goods panel's group headings.
HUD_GROUP_COLOUR :: rl.Color{230, 190, 90, 255}
// Goods rows one wheel notch scrolls.
HUD_SCROLL_ROWS :: 3

// Hud_Goods_Scroll is the goods panel's scroll position and, from its last
// draw, where it lay and how many rows it had and showed (hud_toggle_pointer).
Hud_Goods_Scroll :: struct {
	first:   int,
	rows:    int,
	visible: int,
	rect:    rl.Rectangle,
	// The scrollbar's track; empty when every row fits.
	track:   rl.Rectangle,
}

Civilian_Count :: struct {
	men, women, children, total: int,
}

// civilian_counts counts every player's living people who are not soldiers,
// by settler_class.
civilian_counts :: proc(book: ^Job_Book, settlers: []Job_Settler) -> (counts: [MAX_JOB_PLAYERS]Civilian_Count) {
	for &entry in settlers {
		if entry.dead || entry.player < 0 || entry.player >= MAX_JOB_PLAYERS { continue }
		count := &counts[entry.player]
		switch settler_class(book, entry.jobs.job) {
		case .Soldier: continue
		case .Man:     count.men += 1
		case .Woman:   count.women += 1
		case .Child:   count.children += 1
		}
		count.total += 1
	}
	return
}

// hud_good_listed: every good Type but Cadaver, which is no faction's: a
// carcass lies in the open and hunters of any faction may take food from it.
hud_good_listed :: proc(good: int) -> bool {
	return good >= 0 && good < GOOD_TYPES && good != GOOD_CADAVER
}

// goods_counts sums the whole goods (stock_units) in every standing house of
// each player; stocks are in the session's workplace order.
goods_counts :: proc(workplaces: []Job_Workplace, stocks: []House_Stock) -> (counts: [MAX_JOB_PLAYERS][GOOD_TYPES]int) {
	for &place, w in workplaces {
		if place.destroyed || place.player < 0 || place.player >= MAX_JOB_PLAYERS || w >= len(stocks) { continue }
		for good in 0 ..< GOOD_TYPES {
			if !hud_good_listed(good) { continue }
			counts[place.player][good] += stock_units(&stocks[w], good)
		}
	}
	return
}

// hud_toggle_keys flips the panels whose key went down this frame.
hud_toggle_keys :: proc(viewer: ^Viewer) {
	keys := HUD_PANEL_KEYS
	for key, panel in keys {
		if rl.IsKeyPressed(key) { viewer.hud_hidden ~= {panel} }
	}
}

// hud_toggle_rects lays the toggle bar out below the two centred notice lines
// (draw_game_notices: the peace treaty and the last notice), so neither is
// covered at any window width.
hud_toggle_rects :: proc() -> (rects: [Hud_Panel]rl.Rectangle) {
	labels := HUD_PANEL_LABELS
	size := i32(HUD_PANEL_TEXT_SIZE)
	padding := i32(HUD_PANEL_PADDING)
	x, y := i32(12), i32(12 + 2 * (HUD_TEXT_SIZE + 6))
	for label, panel in labels {
		width := rl.MeasureText(label, size) + 2 * padding
		rects[panel] = rl.Rectangle{f32(x), f32(y), f32(width), f32(size + 2 * padding)}
		x += width + 4
	}
	return
}

// hud_takes_point: a window point lies on one of the toggles, on the goods
// panel, the minimap or the people list shown, which take the pointer from the
// map.
hud_takes_point :: proc(viewer: ^Viewer, position: rl.Vector2) -> bool {
	for rect in hud_toggle_rects() {
		if rl.CheckCollisionPointRec(position, rect) { return true }
	}
	if .Minimap not_in viewer.hud_hidden && rl.CheckCollisionPointRec(position, viewer.minimap.rect) { return true }
	if .People not_in viewer.hud_hidden && rl.CheckCollisionPointRec(position, viewer.people.rect) { return true }
	return .Goods not_in viewer.hud_hidden && rl.CheckCollisionPointRec(position, viewer.hud_goods.rect)
}

// hud_toggle_pointer reports whether the pointer is over a toggle, the
// minimap, the people list or the goods panel (so the click, wheel and
// right-drag do not reach the map), flips the toggle clicked, moves the view
// to the point of the minimap pressed (minimap_pointer), works the people list
// (people_pointer), and scrolls the goods: the wheel by HUD_SCROLL_ROWS a
// notch, a press or drag on the scrollbar's track to that point of the list.
hud_toggle_pointer :: proc(viewer: ^Viewer, pointer: Game_Pointer) -> bool {
	if !viewer.jobs.active { return false }
	rects := hud_toggle_rects()
	for rect, panel in rects {
		if !rl.CheckCollisionPointRec(pointer.position, rect) { continue }
		if pointer.left_pressed { viewer.hud_hidden ~= {panel} }
		return true
	}
	if minimap_pointer(viewer, pointer) { return true }
	if people_pointer(viewer, pointer) { return true }
	scroll := &viewer.hud_goods
	if .Goods in viewer.hud_hidden || !rl.CheckCollisionPointRec(pointer.position, scroll.rect) { return false }
	hidden_rows := scroll.rows - scroll.visible
	if hidden_rows > 0 {
		if pointer.wheel != 0 { scroll.first -= int(pointer.wheel) * HUD_SCROLL_ROWS }
		if pointer.left_down && rl.CheckCollisionPointRec(pointer.position, scroll.track) {
			at := (pointer.position.y - scroll.track.y) / scroll.track.height
			scroll.first = int(at * f32(hidden_rows) + 0.5)
		}
		scroll.first = clamp(scroll.first, 0, hidden_rows)
	}
	return true
}

hud_player_colour :: proc(viewer: ^Viewer, player: int) -> rl.Color {
	colour := FACTION_COLOURS[player_colour(viewer.map_view.player_colors, player)]
	return rl.Color{colour.r, colour.g, colour.b, 255}
}

// hud_player_label names a faction for a panel row, the local player's
// marked "(you)".
hud_player_label :: proc(viewer: ^Viewer, player: int) -> cstring {
	name := military_player_name(viewer, player)
	return player == viewer_local_player(viewer) ? fmt.ctprintf("%s (you)", name) : fmt.ctprintf("%s", name)
}

hud_draw_swatch :: proc(x, y: i32, colour: rl.Color) {
	swatch := i32(HUD_PANEL_TEXT_SIZE - 4)
	rl.DrawRectangle(x, y + 2, swatch, swatch, colour)
	rl.DrawRectangleLines(x, y + 2, swatch, swatch, rl.Color{0, 0, 0, 255})
}

Hud_Table_Row :: struct {
	label:      cstring,
	swatch:     rl.Color,
	has_swatch: bool,
	colour:     rl.Color,
	cells:      []int,
}

// draw_hud_table draws a panel: the title over the label column, a header
// row, then one row per entry; numbers right-aligned, zeros dimmed. A header
// with a swatch (header_swatches[c]) has it drawn before its text. Only
// `visible` rows from `first` are drawn (all when visible < 0), the columns
// sized for every row so they keep their width while the table scrolls.
draw_hud_table :: proc(x0, y0: i32, title: cstring, headers: []cstring, header_swatches: []rl.Color, rows: []Hud_Table_Row, first := 0, visible := -1) -> (width, height: i32) {
	size := i32(HUD_PANEL_TEXT_SIZE)
	padding := i32(HUD_PANEL_PADDING)
	swatch := size - 4
	gap := i32(14)
	label_width := rl.MeasureText(title, size)
	widths := make([]i32, len(headers), context.temp_allocator)
	for header, c in headers { widths[c] = rl.MeasureText(header, size) + (c < len(header_swatches) ? swatch + 4 : 0) }
	for row in rows {
		label_width = max(label_width, rl.MeasureText(row.label, size) + (row.has_swatch ? swatch + 6 : 0))
		for value, c in row.cells { widths[c] = max(widths[c], rl.MeasureText(fmt.ctprintf("%d", value), size)) }
	}
	rights := make([]i32, len(headers), context.temp_allocator)
	edge := label_width
	for w, c in widths {
		edge += gap + w
		rights[c] = edge
	}
	start := clamp(first, 0, len(rows))
	shown := rows[start:visible < 0 ? len(rows) : min(start + visible, len(rows))]
	line := size + 5
	width = padding * 2 + edge
	height = padding * 2 + line * i32(len(shown) + 1)
	rl.DrawRectangle(x0, y0, width, height, rl.Color{0, 0, 0, 150})
	x, y := x0 + padding, y0 + padding
	header_colour := rl.LIGHTGRAY
	dim := rl.Color{140, 140, 140, 255}
	rl.DrawText(title, x, y, size, header_colour)
	for header, c in headers {
		text_width := rl.MeasureText(header, size)
		rl.DrawText(header, x + rights[c] - text_width, y, size, header_colour)
		if c < len(header_swatches) { hud_draw_swatch(x + rights[c] - text_width - 4 - swatch, y, header_swatches[c]) }
	}
	for row in shown {
		y += line
		label_x := x
		if row.has_swatch {
			hud_draw_swatch(x, y, row.swatch)
			label_x += swatch + 6
		}
		rl.DrawText(row.label, label_x, y, size, row.colour)
		for value, c in row.cells {
			text := fmt.ctprintf("%d", value)
			rl.DrawText(text, x + rights[c] - rl.MeasureText(text, size), y, size, value == 0 ? dim : row.colour)
		}
	}
	return
}

// draw_civilian_panel: one row per faction, men, women, children and total.
draw_civilian_panel :: proc(viewer: ^Viewer, x0, y0: i32) -> (width, height: i32) {
	session := &viewer.jobs.session
	present := game_api_present(session)
	counts := civilian_counts(&session.book, session.settlers[:])
	local := viewer_local_player(viewer)
	headers := []cstring{"Men", "Women", "Children", "Total"}
	cells: [MAX_JOB_PLAYERS][4]int
	rows: [MAX_JOB_PLAYERS]Hud_Table_Row
	n := 0
	for p in 0 ..< MAX_JOB_PLAYERS {
		if !present[p] { continue }
		c := counts[p]
		cells[p] = {c.men, c.women, c.children, c.total}
		rows[n] = Hud_Table_Row{
			label = hud_player_label(viewer, p), swatch = hud_player_colour(viewer, p), has_swatch = true,
			colour = p == local ? rl.YELLOW : rl.RAYWHITE, cells = cells[p][:],
		}
		n += 1
	}
	if n == 0 { return }
	return draw_hud_table(x0, y0, "Civilians", headers, nil, rows[:n])
}

// draw_goods_panel: one column per faction (its colour and number, "You" for
// the local player), one row per good, held or not (zeros dimmed), the goods
// grouped under heading rows.
draw_goods_panel :: proc(viewer: ^Viewer, x0, y0, max_height: i32) -> (width, height: i32) {
	viewer.hud_goods.rect = {}
	session := &viewer.jobs.session
	ve := &viewer.jobs.economy
	if !ve.active { return }
	present := game_api_present(session)
	local := viewer_local_player(viewer)
	counts := goods_counts(session.workplaces[:], ve.economy.stocks[:])
	headers: [MAX_JOB_PLAYERS]cstring
	swatches: [MAX_JOB_PLAYERS]rl.Color
	players: [MAX_JOB_PLAYERS]int
	columns := 0
	for p in 0 ..< MAX_JOB_PLAYERS {
		if !present[p] { continue }
		headers[columns] = p == local ? "You" : fmt.ctprintf("P%d", p)
		swatches[columns] = hud_player_colour(viewer, p)
		players[columns] = p
		columns += 1
	}
	if columns == 0 { return }
	cells: [GOOD_TYPES][MAX_JOB_PLAYERS]int
	// The goods in their groups (GOOD_LIST_ORDER), each group under a heading
	// row; a group none of whose goods is listed has no heading.
	rows: [GOOD_TYPES + len(Good_Group)]Hud_Table_Row
	n := 0
	group_names := GOOD_GROUP_NAMES
	heading_group := -1
	for good in GOOD_LIST_ORDER {
		if !hud_good_listed(good) { continue }
		held := false
		for c in 0 ..< columns {
			cells[good][c] = counts[players[c]][good]
			held = held || cells[good][c] > 0
		}
		// Every good the data declares, held or not; a Type it does not declare
		// only when someone holds it.
		declared := ve.has_goods && ve.goods.by_type[good] >= 0
		if !declared && !held { continue }
		if group := good_group(good); int(group) != heading_group {
			heading_group = int(group)
			rows[n] = Hud_Table_Row{label = fmt.ctprintf("%s", group_names[group]), colour = HUD_GROUP_COLOUR}
			n += 1
		}
		name :=ve.has_goods ? good_name(&ve.goods, good) : fmt.tprintf("Good %d", good)
		rows[n] = Hud_Table_Row{label = fmt.ctprintf("  %s", name), colour = rl.RAYWHITE, cells = cells[good][:columns]}
		n += 1
	}
	if n == 0 {
		rows[0] = Hud_Table_Row{label = "nothing stored", colour = rl.Color{140, 140, 140, 255}}
		n = 1
	}
	// Too tall for the space below y0: as many rows as fit are shown, from the
	// scroll position, with a scrollbar on the right.
	scroll := &viewer.hud_goods
	line := i32(HUD_PANEL_TEXT_SIZE + 5)
	visible := min(max(int((max_height - 2 * HUD_PANEL_PADDING) / line) - 1, 4), n)
	scroll.rows, scroll.visible = n, visible
	scroll.first = clamp(scroll.first, 0, n - visible)
	width, height = draw_hud_table(x0, y0, "Goods", headers[:columns], swatches[:columns], rows[:n], scroll.first, visible)
	scroll.track = {}
	if visible < n {
		bar := i32(HUD_SCROLLBAR_WIDTH)
		track_y := y0 + HUD_PANEL_PADDING + line
		track_height := height - 2 * HUD_PANEL_PADDING - line
		rl.DrawRectangle(x0 + width, y0, bar, height, rl.Color{0, 0, 0, 150})
		scroll.track = rl.Rectangle{f32(x0 + width + 2), f32(track_y), f32(bar - 4), f32(track_height)}
		rl.DrawRectangleRec(scroll.track, rl.Color{60, 60, 60, 200})
		thumb_height := max(track_height * i32(visible) / i32(n), 12)
		thumb_y := track_y + (track_height - thumb_height) * i32(scroll.first) / i32(n - visible)
		rl.DrawRectangle(x0 + width + 2, thumb_y, bar - 4, thumb_height, rl.LIGHTGRAY)
		width += bar
	}
	scroll.rect = rl.Rectangle{f32(x0), f32(y0), f32(width), f32(height)}
	return
}

// draw_game_hud draws the toggle bar and the panels shown: the goods on the
// left (its list is the longest), then military and civilians under it to
// their right, the minimap in the bottom-left corner, under the goods, and the
// people list in the top-right corner. Nothing without a running mission.
// Drawn on the window.
draw_game_hud :: proc(viewer: ^Viewer) {
	draw_game_hud_in(viewer, rl.GetScreenWidth(), rl.GetScreenHeight())
}

// draw_game_hud_on_layer draws it over the mission layer (a capture), whose
// size is the game view's, not the window's.
draw_game_hud_on_layer :: proc(viewer: ^Viewer) {
	view_width, view_height := game_view_size(viewer)
	draw_game_hud_in(viewer, i32(view_width), i32(view_height))
}

// draw_game_hud_in draws it in an area `area_width` by `area_height` pixels.
draw_game_hud_in :: proc(viewer: ^Viewer, area_width, area_height: i32) {
	viewer.minimap.rect = {}
	viewer.people.rect = {}
	if !viewer.jobs.active { return }
	rects := hud_toggle_rects()
	labels := HUD_PANEL_LABELS
	size := i32(HUD_PANEL_TEXT_SIZE)
	padding := i32(HUD_PANEL_PADDING)
	for rect, panel in rects {
		on := panel not_in viewer.hud_hidden
		rl.DrawRectangleRec(rect, on ? rl.Color{40, 80, 40, 200} : rl.Color{0, 0, 0, 150})
		rl.DrawRectangleLinesEx(rect, 1, on ? rl.LIME : rl.GRAY)
		rl.DrawText(labels[panel], i32(rect.x) + padding, i32(rect.y) + padding, size, on ? rl.RAYWHITE : rl.LIGHTGRAY)
	}
	x := i32(rects[.Military].x)
	top := i32(rects[.Military].y + rects[.Military].height) + HUD_PANEL_GAP
	// The minimap's corner is kept free of the goods list.
	bottom := area_height - 12
	if .Minimap not_in viewer.hud_hidden {
		if _, height := minimap_size(viewer); height > 0 {
			draw_minimap(viewer, x + MINIMAP_FRAME, bottom - MINIMAP_FRAME - height)
			bottom -= height + 2 * MINIMAP_FRAME + HUD_PANEL_GAP
		}
	}
	if .Goods not_in viewer.hud_hidden {
		width, height := draw_goods_panel(viewer, x, top, bottom - top)
		if height > 0 { x += width + HUD_PANEL_GAP }
	}
	y := top
	if .Military not_in viewer.hud_hidden {
		_, height := draw_military_panel(viewer, x, y)
		if height > 0 { y += height + HUD_PANEL_GAP }
	}
	if .Civilians not_in viewer.hud_hidden {
		_, _ = draw_civilian_panel(viewer, x, y)
	}
	if .People not_in viewer.hud_hidden {
		draw_people_panel(viewer, area_width - 12, top, area_height - 12 - top)
	}
}
