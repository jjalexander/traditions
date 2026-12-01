package cultures

import "core:fmt"
import rl "vendor:raylib"

// The military HUD (the user's request, not the original's): a panel in the
// mission's top-left corner with one row per faction still in the game and ten
// columns: archers, swordsmen and spearmen, each by rank I, II and III, and the
// total, so the armies can be compared at a glance. M hides and shows it.
// Soldiers inside a house (a barracks, a tower) count too.

Military_Weapon :: enum {
	Archer,
	Swordsman,
	Spearman,
	// A soldier job none of the weapons below names: counted in the total only.
	Other,
}

Military_Count :: struct {
	// Per weapon, rank I, II and III.
	units: [Military_Weapon][3]int,
	total: int,
}

// military_weapon is a soldier job's weapon: the Viking ranks 79-87 and the
// tribes' own warriors (tribe_warriors.odin: Native American archer 40,
// soldier 41, spearman 42; the Inuit's one warrior, the escimo spearman 43;
// the escimo archer 44, job_is_archer).
military_weapon :: proc(job: int) -> Military_Weapon {
	switch job {
	case 79 ..= 81, 40, 44: return .Archer
	case 82 ..= 84, 41:     return .Swordsman
	case 85 ..= 87, 42, 43: return .Spearman
	}
	return .Other
}

// military_counts counts every player's living soldiers: the people whose job
// type is a soldier's (MasterType), by weapon and rank (ai_soldier_rank: the
// tribes' warriors have rank I only).
military_counts :: proc(book: ^Job_Book, settlers: []Job_Settler) -> (counts: [MAX_JOB_PLAYERS]Military_Count) {
	for &entry in settlers {
		if entry.dead || entry.player < 0 || entry.player >= MAX_JOB_PLAYERS { continue }
		if settler_class(book, entry.jobs.job) != .Soldier { continue }
		count := &counts[entry.player]
		count.units[military_weapon(entry.jobs.job)][clamp(ai_soldier_rank(entry.jobs.job), 1, 3) - 1] += 1
		count.total += 1
	}
	return
}

MILITARY_HUD_WEAPONS :: [3]Military_Weapon{.Archer, .Swordsman, .Spearman}
MILITARY_HUD_WEAPON_NAMES :: [3]cstring{"Archers", "Swordsmen", "Spearmen"}
MILITARY_HUD_RANK_NAMES :: [3]cstring{"I", "II", "III"}
// Three weapons by three ranks, then the total.
MILITARY_HUD_COLUMNS :: 10

// military_columns is a faction's row: each weapon's ranks I-III in
// MILITARY_HUD_WEAPONS order, then the total.
military_columns :: proc(count: ^Military_Count) -> (cells: [MILITARY_HUD_COLUMNS]int) {
	for weapon, w in MILITARY_HUD_WEAPONS {
		for r in 0 ..< 3 { cells[w * 3 + r] = count.units[weapon][r] }
	}
	cells[MILITARY_HUD_COLUMNS - 1] = count.total
	return
}

// military_player_name names a faction as the lobby did ("The Sorensens")
// when the running mission came from the lobby, else by its tribe and number.
military_player_name :: proc(viewer: ^Viewer, player: int) -> string {
	lobby := &viewer.lobby
	if lobby.active && lobby.map_path == viewer.game_map {
		for i in 0 ..< lobby.count {
			if lobby.slots[i].player == player && lobby.slots[i].tribe_name != "" { return lobby.slots[i].tribe_name }
		}
	}
	tribe := player < len(viewer.jobs.session.tribes) ? viewer.jobs.session.tribes[player].tribe : 0
	return fmt.tprintf("P%d %s", player, tribe_display_name(tribe))
}

// The table's text size: smaller than the notices', so ten columns fit.
MILITARY_HUD_TEXT_SIZE :: 16

// smoke_military_hud checks the HUD's counts against the session (every
// living soldier of a player counted once, under his player, one weapon and
// one rank) and writes the panel drawn over the mission to `capture`.
smoke_military_hud :: proc(viewer: ^Viewer, capture: string) -> bool {
	session := &viewer.jobs.session
	counts := military_counts(&session.book, session.settlers[:])
	present := game_api_present(session)
	expected: [MAX_JOB_PLAYERS]int
	for &entry, i in session.settlers {
		if entry.dead || entry.player < 0 || entry.player >= MAX_JOB_PLAYERS || !settler_is_soldier(session, i) { continue }
		expected[entry.player] += 1
	}
	ok := true
	rows := 0
	for p in 0 ..< MAX_JOB_PLAYERS {
		c := &counts[p]
		units := 0
		for ranks in c.units { units += ranks[0] + ranks[1] + ranks[2] }
		ok = ok && c.total == expected[p] && units == c.total
		if !present[p] { continue }
		rows += 1
		fmt.printfln("SMOKE GAME military player %d %q: archers %v swordsmen %v spearmen %v other %v total %d (soldiers %d)",
			p, military_player_name(viewer, p), c.units[.Archer], c.units[.Swordsman], c.units[.Spearman], c.units[.Other], c.total, expected[p])
	}
	hidden := viewer.hide_military
	viewer.hide_military = false
	capture_mission_layer(viewer, capture, overlay = draw_military_hud)
	viewer.hide_military = hidden
	fmt.printfln("SMOKE GAME military rows %d counts ok %v capture %s", rows, ok, capture)
	return ok && rows > 0
}

// draw_military_hud draws the panel; nothing while hidden (M) or without a
// running mission. Two header rows: each weapon over its three rank columns,
// then the ranks. Zeros are dimmed so the soldiers a faction has stand out.
draw_military_hud :: proc(viewer: ^Viewer) {
	if viewer.hide_military || !viewer.jobs.active { return }
	session := &viewer.jobs.session
	present := game_api_present(session)
	counts := military_counts(&session.book, session.settlers[:])
	local := viewer_local_player(viewer)

	size := i32(MILITARY_HUD_TEXT_SIZE)
	padding := i32(6)
	swatch := size - 4
	rank_gap := i32(10)
	group_gap := i32(18)
	weapon_names := MILITARY_HUD_WEAPON_NAMES
	rank_names := MILITARY_HUD_RANK_NAMES

	// Column widths: the widest of the rank label and every row's cell; a
	// weapon name wider than its three columns widens them.
	headers: [MILITARY_HUD_COLUMNS]cstring
	for c in 0 ..< MILITARY_HUD_COLUMNS - 1 { headers[c] = rank_names[c % 3] }
	headers[MILITARY_HUD_COLUMNS - 1] = "Total"
	widths: [MILITARY_HUD_COLUMNS]i32
	for header, c in headers { widths[c] = rl.MeasureText(header, size) }
	names: [MAX_JOB_PLAYERS]cstring
	cells: [MAX_JOB_PLAYERS][MILITARY_HUD_COLUMNS]int
	name_width := rl.MeasureText("Military", size)
	rows := 0
	for p in 0 ..< MAX_JOB_PLAYERS {
		if !present[p] { continue }
		rows += 1
		name := military_player_name(viewer, p)
		names[p] = p == local ? fmt.ctprintf("%s (you)", name) : fmt.ctprintf("%s", name)
		name_width = max(name_width, swatch + 6 + rl.MeasureText(names[p], size))
		cells[p] = military_columns(&counts[p])
		for value, c in cells[p] { widths[c] = max(widths[c], rl.MeasureText(fmt.ctprintf("%d", value), size)) }
	}
	if rows == 0 { return }
	for g in 0 ..< 3 {
		span := widths[g * 3] + widths[g * 3 + 1] + widths[g * 3 + 2] + 2 * rank_gap
		extra := rl.MeasureText(weapon_names[g], size) - span
		if extra > 0 { for r in 0 ..< 3 { widths[g * 3 + r] += (extra + 2 - i32(r)) / 3 } }
	}
	// Each column's right edge from the name column's: a wider gap before
	// each weapon and the total.
	rights: [MILITARY_HUD_COLUMNS]i32
	edge := name_width
	for c in 0 ..< MILITARY_HUD_COLUMNS {
		edge += (c % 3 == 0 ? group_gap : rank_gap) + widths[c]
		rights[c] = edge
	}

	line := size + 5
	width := padding * 2 + edge
	height := padding * 2 + line * i32(rows + 2)
	// Below the two centred notice lines (draw_game_notices: the peace treaty
	// and the last notice), so neither is covered at any window width.
	x0, y0 := i32(12), i32(12 + 2 * (HUD_TEXT_SIZE + 6))
	rl.DrawRectangle(x0, y0, width, height, rl.Color{0, 0, 0, 150})
	x := x0 + padding
	y := y0 + padding
	header_colour := rl.LIGHTGRAY
	dim := rl.Color{140, 140, 140, 255}

	// Header row 1: the weapons, centred and underlined over their columns,
	// and the total.
	rl.DrawText("Military", x, y, size, header_colour)
	for g in 0 ..< 3 {
		left := x + rights[g * 3] - widths[g * 3]
		right := x + rights[g * 3 + 2]
		text_width := rl.MeasureText(weapon_names[g], size)
		rl.DrawText(weapon_names[g], left + (right - left - text_width) / 2, y, size, header_colour)
		rl.DrawLine(left, y + size + 1, right, y + size + 1, dim)
	}
	total := headers[MILITARY_HUD_COLUMNS - 1]
	rl.DrawText(total, x + rights[MILITARY_HUD_COLUMNS - 1] - rl.MeasureText(total, size), y, size, header_colour)
	// Header row 2: the ranks, right-aligned like the numbers under them.
	y += line
	for c in 0 ..< MILITARY_HUD_COLUMNS - 1 {
		rl.DrawText(headers[c], x + rights[c] - rl.MeasureText(headers[c], size), y, size, header_colour)
	}
	for p in 0 ..< MAX_JOB_PLAYERS {
		if !present[p] { continue }
		y += line
		colour := FACTION_COLOURS[player_colour(viewer.map_view.player_colors, p)]
		rl.DrawRectangle(x, y + 2, swatch, swatch, rl.Color{colour.r, colour.g, colour.b, 255})
		rl.DrawRectangleLines(x, y + 2, swatch, swatch, rl.Color{0, 0, 0, 255})
		text_colour := p == local ? rl.YELLOW : rl.RAYWHITE
		rl.DrawText(names[p], x + swatch + 6, y, size, text_colour)
		for value, c in cells[p] {
			text := fmt.ctprintf("%d", value)
			rl.DrawText(text, x + rights[c] - rl.MeasureText(text, size), y, size, value == 0 ? dim : text_colour)
		}
	}
}
