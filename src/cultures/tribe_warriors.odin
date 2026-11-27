package cultures

// Every person the original creates passes through 0x41102b, which swaps a
// Viking warrior's job for his tribe's own before the person exists
// (0x411057-0x4110b7). Only the six player slots have a tribe, read from the
// players table (word at 0x4bce17 + 0x33 * player). The swap is fixed in code,
// not read from tribes.cif's AllowedJobs:
//
//   job 79-81 (archers):  Inuit (tribe 3) 43, Native Americans (tribe 4) 40
//   job 82-84 (soldiers): Inuit 43, Native Americans 41
//   job 85-87 (spearmen): Inuit 43, Native Americans 42
//
// Without it the scripts' Viking warriors of those tribes stand in Viking
// bodies, for which the tribe's head overlays hold no frames, so they draw
// headless (docs/research/rendering/spec_heads.md section 3). Observed in the
// original on c1_02: the script's two soldier_a, three spearman_a (player 1)
// and four spearman_c (player 2) are escimo spearmen (job 43) at the same cells.

TRIBE_INUIT :: 3
TRIBE_NATIVE_AMERICANS :: 4

// tribe_creation_job is the job 0x41102b creates for a script or game job; a
// tribe of -1 (no player slot) keeps it.
tribe_creation_job :: proc(tribe, job: int) -> int {
	if tribe != TRIBE_INUIT && tribe != TRIBE_NATIVE_AMERICANS { return job }
	native := -1
	switch job {
	case 79 ..= 81: native = 40
	case 82 ..= 84: native = 41
	case 85 ..= 87: native = 42
	case: return job
	}
	return tribe == TRIBE_INUIT ? 43 : native
}

// mission_apply_tribe_jobs gives each scripted creature the job the original
// creates him with, before the people are built from the script.
mission_apply_tribe_jobs :: proc(mission: ^Mission_Definition, tribes: ^Tribe_Set) {
	ids := mission_tribe_ids(mission, tribes)
	for &creature in mission.creatures {
		if creature.player < 0 || creature.player >= MAX_JOB_PLAYERS { continue }
		creature.creature_type = tribe_creation_job(ids[creature.player], creature.creature_type)
	}
}
