package cultures

import "core:testing"

// The military HUD's counts (viewer_military.odin): living soldiers per player
// by weapon and rank; civilians, the dead and people of no player left out.
@(test)
military_counts_soldiers_by_player_weapon_and_rank :: proc(t: ^testing.T) {
	book: Job_Book
	book.types = make([dynamic]Job_Type)
	book.type_by_job = make(map[int]int)
	defer { delete(book.types); delete(book.type_by_job) }
	add :: proc(book: ^Job_Book, job, flags: int) {
		book.type_by_job[job] = len(book.types)
		append(&book.types, Job_Type{job = job, flags = flags})
	}
	soldier := MASTER_TYPE_SOLDIER | MASTER_TYPE_MALE | MASTER_TYPE_HUMAN
	for job in 79 ..= 87 { add(&book, job, soldier) }
	for job in 40 ..= 44 { add(&book, job, soldier) }
	add(&book, 1, MASTER_TYPE_MALE | MASTER_TYPE_HUMAN)

	person :: proc(player, job: int, dead := false) -> Job_Settler {
		entry := Job_Settler{player = player, dead = dead}
		entry.jobs.job = job
		return entry
	}
	settlers := []Job_Settler{
		person(0, 79), person(0, 81), person(0, 85), person(0, 86), person(0, 87),
		person(0, 1), // a civilian
		person(0, 84, dead = true),
		person(2, 82), person(2, 83), person(2, 41), person(2, 43), person(2, 40),
		person(255, 85), // no player
	}
	counts := military_counts(&book, settlers)

	testing.expect_value(t, counts[0].total, 5)
	testing.expect_value(t, counts[0].units[.Archer], [3]int{1, 0, 1})
	testing.expect_value(t, counts[0].units[.Swordsman], [3]int{0, 0, 0})
	testing.expect_value(t, counts[0].units[.Spearman], [3]int{1, 1, 1})

	// The tribes' warriors count under their weapon, at rank I.
	testing.expect_value(t, counts[2].total, 5)
	testing.expect_value(t, counts[2].units[.Archer], [3]int{1, 0, 0})
	testing.expect_value(t, counts[2].units[.Swordsman], [3]int{2, 1, 0})
	testing.expect_value(t, counts[2].units[.Spearman], [3]int{1, 0, 0})

	testing.expect_value(t, counts[1].total, 0)

	// The row: archers I-III, swordsmen I-III, spearmen I-III, total.
	testing.expect_value(t, military_columns(&counts[0]), [MILITARY_HUD_COLUMNS]int{1, 0, 1, 0, 0, 0, 1, 1, 1, 5})
	testing.expect_value(t, military_columns(&counts[2]), [MILITARY_HUD_COLUMNS]int{1, 0, 0, 2, 1, 0, 1, 0, 0, 5})
}
