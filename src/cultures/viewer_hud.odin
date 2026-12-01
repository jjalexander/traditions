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
//   huts alike), one row per good (all of them, held or not), one column per
//   faction.
// A click on a toggle, or its key (M, P, I), hides and shows its panel; all are
// shown when a mission starts.

Hud_Panel :: enum {
	Military,
	Civilians,
	Goods,
}

HUD_PANEL_LABELS :: [Hud_Panel]cstring {
	.Military  = "Military [M]",
	.Civilians = "Civilians [P]",
	.Goods     = "Goods [I]",
}
HUD_PANEL_KEYS :: [Hud_Panel]rl.KeyboardKey {
	.Military  = .M,
	.Civilians = .P,
	.Goods     = .I,
}

// The panels' text size: smaller than the notices', so the tables fit.
HUD_PANEL_TEXT_SIZE :: 16
HUD_PANEL_PADDING :: 6
HUD_PANEL_GAP :: 6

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

// goods_counts sums the whole goods (stock_units) in every standing house of
// each player; stocks are in the session's workplace order.
goods_counts :: proc(workplaces: []Job_Workplace, stocks: []House_Stock) -> (counts: [MAX_JOB_PLAYERS][GOOD_TYPES]int) {
	for &place, w in workplaces {
		if place.destroyed || place.player < 0 || place.player >= MAX_JOB_PLAYERS || w >= len(stocks) { continue }
		for good in 0 ..< GOOD_TYPES { counts[place.player][good] += stock_units(&stocks[w], good) }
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

// hud_over_toggle: a window point lies on one of the toggles.
hud_over_toggle :: proc(position: rl.Vector2) -> bool {
	for rect in hud_toggle_rects() {
		if rl.CheckCollisionPointRec(position, rect) { return true }
	}
	return false
}

// hud_toggle_pointer reports whether the pointer is over a toggle (so the
// click, wheel and right-drag do not reach the map) and flips the one clicked.
hud_toggle_pointer :: proc(viewer: ^Viewer, pointer: Game_Pointer) -> bool {
	if !viewer.jobs.active { return false }
	rects := hud_toggle_rects()
	for rect, panel in rects {
		if !rl.CheckCollisionPointRec(pointer.position, rect) { continue }
		if pointer.left_pressed { viewer.hud_hidden ~= {panel} }
		return true
	}
	return false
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
// with a swatch (header_swatches[c]) has it drawn before its text.
draw_hud_table :: proc(x0, y0: i32, title: cstring, headers: []cstring, header_swatches: []rl.Color, rows: []Hud_Table_Row) -> (width, height: i32) {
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
	line := size + 5
	width = padding * 2 + edge
	height = padding * 2 + line * i32(len(rows) + 1)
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
	for row in rows {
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
// the local player), one row per good, held or not (zeros dimmed).
draw_goods_panel :: proc(viewer: ^Viewer, x0, y0, max_height: i32) -> (width, height: i32) {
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
	rows: [GOOD_TYPES]Hud_Table_Row
	n := 0
	for good in 0 ..< GOOD_TYPES {
		held := false
		for c in 0 ..< columns {
			cells[good][c] = counts[players[c]][good]
			held = held || cells[good][c] > 0
		}
		// Every good the data declares, held or not; a Type it does not declare
		// only when someone holds it.
		declared := ve.has_goods && ve.goods.by_type[good] >= 0
		if !declared && !held { continue }
		name := ve.has_goods ? good_name(&ve.goods, good) : fmt.tprintf("Good %d", good)
		rows[n] = Hud_Table_Row{label = fmt.ctprintf("%s", name), colour = rl.RAYWHITE, cells = cells[good][:columns]}
		n += 1
	}
	if n == 0 {
		rows[0] = Hud_Table_Row{label = "nothing stored", colour = rl.Color{140, 140, 140, 255}}
		n = 1
	}
	// Too tall for the space below y0: the list wraps into blocks side by side,
	// as even as they can be, each under its own header row.
	line := i32(HUD_PANEL_TEXT_SIZE + 5)
	per_block := max(int((max_height - 2 * HUD_PANEL_PADDING) / line) - 1, 4)
	blocks := (n + per_block - 1) / per_block
	per_block = (n + blocks - 1) / blocks
	x := x0
	for first := 0; first < n; first += per_block {
		block_width, block_height := draw_hud_table(x, y0, "Goods", headers[:columns], swatches[:columns], rows[first:min(first + per_block, n)])
		x += block_width + HUD_PANEL_GAP
		width = x - x0 - HUD_PANEL_GAP
		height = max(height, block_height)
	}
	return
}

// draw_game_hud draws the toggle bar and the panels shown: the goods on the
// left (its list is the longest), then military and civilians under it to
// their right.
// Nothing without a running mission. Drawn on the window.
draw_game_hud :: proc(viewer: ^Viewer) {
	draw_game_hud_in(viewer, rl.GetScreenHeight())
}

// draw_game_hud_on_layer draws it over the mission layer (a capture), whose
// height is the game view's, not the window's.
draw_game_hud_on_layer :: proc(viewer: ^Viewer) {
	_, view_height := game_view_size(viewer)
	draw_game_hud_in(viewer, i32(view_height))
}

// draw_game_hud_in draws it in an area `area_height` pixels tall.
draw_game_hud_in :: proc(viewer: ^Viewer, area_height: i32) {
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
	if .Goods not_in viewer.hud_hidden {
		width, height := draw_goods_panel(viewer, x, top, area_height - top - 12)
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
}
