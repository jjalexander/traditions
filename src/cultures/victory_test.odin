package cultures

import "core:testing"

// The user's rule: once a player is eliminated and every player left is a
// friend of every other both ways, those players have won; not at the start
// (nobody eliminated), not while an enemy or a one-way friend is left.
@(test)
game_is_won_when_only_mutual_friends_are_left :: proc(t: ^testing.T) {
	in_play, eliminated: [MAX_JOB_PLAYERS]bool
	for p in 0 ..< 5 { in_play[p] = true }
	attitude: [COMBAT_PLAYERS][COMBAT_PLAYERS]int
	for a in 0 ..< COMBAT_PLAYERS { for b in 0 ..< COMBAT_PLAYERS { attitude[a][b] = a == b ? 100 : 30 } }
	attitude[3][4], attitude[4][3] = 70, 70
	// Nobody eliminated: undecided, even among friends.
	_, won := game_winners(in_play, eliminated, &attitude, 70)
	testing.expect(t, !won)
	// Players 0 and 1 gone, 2 an enemy still in it: undecided.
	eliminated[0], eliminated[1] = true, true
	_, won = game_winners(in_play, eliminated, &attitude, 70)
	testing.expect(t, !won)
	// Player 2 gone: the Mayans (3) and the Inuit (4) have won.
	eliminated[2] = true
	winners: [MAX_JOB_PLAYERS]bool
	winners, won = game_winners(in_play, eliminated, &attitude, 70)
	testing.expect(t, won)
	testing.expect(t, winners[3] && winners[4] && !winners[0] && !winners[2])
	// A friend one way only: undecided.
	attitude[4][3] = 50
	_, won = game_winners(in_play, eliminated, &attitude, 70)
	testing.expect(t, !won)
	// The last one standing has won alone.
	eliminated[4] = true
	winners, won = game_winners(in_play, eliminated, &attitude, 70)
	testing.expect(t, won && winners[3] && !winners[4])
}
