package cultures

import "core:fmt"
import "core:strings"

// Victory (the user's rule, not the original's: the original's mission goals
// and its loss screen are not built). Once a player has been eliminated
// (needs_check_elimination: nobody of his left) and every player still in the
// game is a friend of every other, both ways (attitude friend_at_least,
// config/combat.yaml), those players have won: the game says so and pauses
// (viewer_check_victory), and the game API's /state reports it [O: the user
// saw the Mayans and the Inuit, allies, left alone on f_005 at 381:13 while
// the game ran on]. Space resumes it and it runs on; the win stays decided
// and does not pause it again [O: the user: "only pause on win, allow me to
// unpause after"].

Victory :: struct {
	over:    bool,
	winners: [MAX_JOB_PLAYERS]bool,
	// The game time it was decided at.
	seconds: f64,
}

// game_winners: the players left, and whether they have won: at least one
// player in the game was eliminated, at least one is left, and every two of
// those left are friends both ways. A player beyond COMBAT_PLAYERS has no
// attitudes and is nobody's friend.
game_winners :: proc(in_play, eliminated: [MAX_JOB_PLAYERS]bool, attitude: ^[COMBAT_PLAYERS][COMBAT_PLAYERS]int, friend_at_least: int) -> (winners: [MAX_JOB_PLAYERS]bool, won: bool) {
	left, lost := 0, 0
	for p in 0 ..< MAX_JOB_PLAYERS {
		if !in_play[p] { continue }
		if eliminated[p] { lost += 1 } else { winners[p], left = true, left + 1 }
	}
	if left == 0 || lost == 0 { return {}, false }
	for a in 0 ..< MAX_JOB_PLAYERS {
		if !winners[a] { continue }
		for b in 0 ..< MAX_JOB_PLAYERS {
			if a == b || !winners[b] { continue }
			if a >= COMBAT_PLAYERS || b >= COMBAT_PLAYERS { return {}, false }
			if attitude[a][b] < friend_at_least || attitude[b][a] < friend_at_least { return {}, false }
		}
	}
	return winners, true
}

// viewer_check_victory decides the game once, after a step: the winners are
// announced and the game pauses (Viewer.paused: viewer_sim_frame runs no
// steps until Space; draw_game_notices keeps the line on screen).
viewer_check_victory :: proc(viewer: ^Viewer) {
	v := &viewer.victory
	jobs := &viewer.jobs
	if v.over || !jobs.economy.active || !jobs.combat.active { return }
	needs := &jobs.economy.economy.needs
	winners, won := game_winners(needs.in_play, needs.eliminated, &jobs.combat.state.attitude, jobs.combat.config.rules.friend_at_least)
	if !won { return }
	v.over, v.winners, v.seconds = true, winners, jobs.economy.economy.seconds
	viewer.paused = true
	job_notice(jobs, "%s", victory_text(viewer))
}

// victory_text names the winners, the local player as "You" and first, the
// others by their HUD names (military_player_name): "You have won", "P3 Mayans
// and P4 Eskimos have won".
victory_text :: proc(viewer: ^Viewer) -> string {
	local := viewer_local_player(viewer)
	names := make([dynamic]string, context.temp_allocator)
	if local >= 0 && local < MAX_JOB_PLAYERS && viewer.victory.winners[local] { append(&names, "You") }
	for won, p in viewer.victory.winners {
		if won && p != local { append(&names, military_player_name(viewer, p)) }
	}
	return fmt.tprintf("%s %s won", victory_join(names[:]), len(names) == 1 && names[0] != "You" ? "has" : "have")
}

// victory_join lists names as "A", "A and B", "A, B and C".
victory_join :: proc(names: []string) -> string {
	b := strings.builder_make(context.temp_allocator)
	for name, i in names {
		if i > 0 { strings.write_string(&b, i == len(names) - 1 ? " and " : ", ") }
		strings.write_string(&b, name)
	}
	return strings.to_string(b)
}
