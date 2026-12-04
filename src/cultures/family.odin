package cultures

// Homes, marriage and children: the session's part (docs/NEEDS.md
// "Families"). The rules follow docs/research/needs/fork_a.md ("Homes",
// "Marriage itself", "Birth") and left_out_mechanics.md Q11. The walking
// parts (Look for spouse, the birth at home) are economy_orders.odin.
//
// - A dwelling (house type State bit 1) holds 1, 2, 3 or 5 families for its
//   Level 0..3 (type+0x4a, 0x418a3f). A family is a resident woman with her
//   resident husband and her linked child, or any other resident alone (a
//   single man, a child whose mother lives elsewhere) (0x418931).
// - The room test (0x418820): he already lives there, his spouse does, he is
//   a child, or the families are fewer than the capacity. 0x419c27 adds the
//   dwelling test.
// - set_home (0x413214) moves him in and brings his spouse and his linked
//   child; leave_home (0x41233f) takes them out with him when they lived in
//   the same home.
// - marry (0x415163): same player, both adult, opposite sex, both single.
//   The couple moves, families included, into the home nearer the man's
//   workplace when both have one (a's home when the man has no workplace),
//   else into the one home there is.
// - The baby (0x415506): job 4 (boy) or 5 (girl) at the home, linked to the
//   mother, living in her home, with the six random characteristic points.

// Families a dwelling holds by its type's Level 0..3 (0x418a3f).
DWELLING_FAMILIES :: [4]int{1, 2, 3, 5}
// The newborns' jobs (creatures.cif MasterJob 4 baby_male, 5 baby_female) and
// the birth orders that name them (H+0x22).
JOB_BABY_BOY :: 4
JOB_BABY_GIRL :: 5
BIRTH_ORDER_BOY :: JOB_BABY_BOY
BIRTH_ORDER_GIRL :: JOB_BABY_GIRL

// family_house_jobs is a workplace's house type entry in the book, nil for
// none.
@(private = "file")
family_house_jobs :: proc(session: ^Job_Session, workplace: int) -> ^House_Jobs {
	if workplace < 0 || workplace >= len(session.workplaces) { return nil }
	// A building site is no dwelling or barracks until it is finished.
	if session.workplaces[workplace].building { return nil }
	house := session.workplaces[workplace].house
	if house < 0 || house >= len(session.book.houses) { return nil }
	return &session.book.houses[house]
}

// house_is_dwelling: the house type's State has bit 1 (a dwelling).
house_is_dwelling :: proc(session: ^Job_Session, workplace: int) -> bool {
	jobs := family_house_jobs(session, workplace)
	return jobs != nil && jobs.state & HOUSE_STATE_DWELLING != 0
}

// house_is_barracks: the house type's State has bit 64 (0x40, the barracks).
house_is_barracks :: proc(session: ^Job_Session, workplace: int) -> bool {
	jobs := family_house_jobs(session, workplace)
	return jobs != nil && jobs.state & HOUSE_STATE_BARRACKS != 0
}

// house_is_defended: the house type's State has bit 128 (0x80): archers may be
// stationed in it (Guard_House, task 47; SPEC 1.4, 3.8): the tower, the
// warehouses and headquarters, and the other tribes' towers and barracks.
house_is_defended :: proc(session: ^Job_Session, workplace: int) -> bool {
	jobs := family_house_jobs(session, workplace)
	return jobs != nil && jobs.state & HOUSE_STATE_DEFENDED != 0
}

// house_shelters_archers: an archer inside the house shoots from it at
// enemies within its ExplorationRadius, whatever brought him in (stationed,
// eating, sleeping): a store (State 8, the supply tent included) or a
// defended house (State 128: towers, warehouses, headquarters), not a
// barracks [O: the user: any archer inside a store, tower or headquarters
// shoots; the original shoots only from Guard_House, stationed archers, and
// Civil_defense, sheltering civilians].
house_shelters_archers :: proc(session: ^Job_Session, workplace: int) -> bool {
	jobs := family_house_jobs(session, workplace)
	if jobs == nil || jobs.state & HOUSE_STATE_BARRACKS != 0 { return false }
	return jobs.state & (HOUSE_STATE_STORAGE | HOUSE_STATE_DEFENDED) != 0
}

// job_is_archer: the archer class that stationing accepts (0x415d09): the
// Indian (40) and Eskimo (44) archers and the Viking Archer I..III (79..81).
job_is_archer :: proc(job: int) -> bool {
	return job == 40 || job == 44 || (job >= 79 && job <= 81)
}

// dwelling_capacity is how many families a dwelling holds (0x418a3f); 0 for
// a house that is no dwelling.
dwelling_capacity :: proc(session: ^Job_Session, workplace: int) -> int {
	if !house_is_dwelling(session, workplace) { return 0 }
	table := DWELLING_FAMILIES
	return table[clamp(family_house_jobs(session, workplace).level, 0, len(table) - 1)]
}

@(private = "file")
family_lives_in :: proc(session: ^Job_Session, settler, home: int) -> bool {
	if settler < 0 || settler >= len(session.settlers) { return false }
	entry := &session.settlers[settler]
	return !entry.dead && entry.has_home && entry.home == home
}

// settler_is_adult: no child or baby bit (0x412099).
settler_is_adult :: proc(session: ^Job_Session, settler: int) -> bool {
	job_type, known := job_type_for(&session.book, session.settlers[settler].jobs.job)
	return known && job_type.flags & MASTER_TYPE_HUMAN != 0 && job_type.flags & (MASTER_TYPE_CHILD | MASTER_TYPE_BABY) == 0
}

settler_is_female :: proc(session: ^Job_Session, settler: int) -> bool {
	job_type, known := job_type_for(&session.book, session.settlers[settler].jobs.job)
	return known && job_type.flags & MASTER_TYPE_FEMALE != 0
}

settler_is_male :: proc(session: ^Job_Session, settler: int) -> bool {
	job_type, known := job_type_for(&session.book, session.settlers[settler].jobs.job)
	return known && job_type.flags & MASTER_TYPE_MALE != 0
}

settler_is_soldier :: proc(session: ^Job_Session, settler: int) -> bool {
	job_type, known := job_type_for(&session.book, session.settlers[settler].jobs.job)
	return known && job_type.flags & MASTER_TYPE_SOLDIER != 0
}

// home_families counts a home's families (0x418931): each resident woman
// starts one, which her resident husband and her linked child join; every
// other resident is a family of his own.
home_families :: proc(session: ^Job_Session, home: int) -> int {
	count := 0
	for &entry, i in session.settlers {
		if !family_lives_in(session, i, home) { continue }
		if settler_is_adult(session, i) && settler_is_female(session, i) { count += 1; continue }
		if !settler_is_adult(session, i) {
			if entry.has_mother && family_lives_in(session, entry.mother, home) { continue }
			count += 1
			continue
		}
		// A man joins his wife's family when she lives here.
		if entry.has_partner && family_lives_in(session, entry.partner, home) && settler_is_female(session, entry.partner) { continue }
		count += 1
	}
	return count
}

// home_residents counts the living people whose home it is.
home_residents :: proc(session: ^Job_Session, home: int) -> int {
	count := 0
	for _, i in session.settlers { if family_lives_in(session, i, home) { count += 1 } }
	return count
}

// Family_Group is a run of home_family_order's list that forms one family.
Family_Group :: struct {
	first, count: int,
}

// home_family_order appends `residents` (settler indices of one home, in
// settler order) to `out` family by family, by the families home_families
// counts (0x418931): each adult woman among them with her husband and her
// linked child among them, as husband, wife, child, the families in the
// women's order; then everyone who is a family of his own (a single man or
// woman, a child whose mother is not among them), in settler order. Each
// family of two or more is appended to `groups` as its run of `out`
// [O: the user wants a house's residents shown family by family].
home_family_order :: proc(session: ^Job_Session, residents: []int, out: ^[dynamic]int, groups: ^[dynamic]Family_Group) {
	position :: proc(residents: []int, settler: int) -> int {
		for resident, k in residents { if resident == settler { return k } }
		return -1
	}
	used := make([]bool, len(residents), context.temp_allocator)
	for woman, k in residents {
		if !settler_is_adult(session, woman) || !settler_is_female(session, woman) { continue }
		entry := &session.settlers[woman]
		husband := entry.has_partner ? position(residents, entry.partner) : -1
		if husband >= 0 && (used[husband] || settler_is_female(session, entry.partner)) { husband = -1 }
		child := entry.has_child ? position(residents, entry.child) : -1
		if child >= 0 {
			linked := &session.settlers[entry.child]
			if used[child] || !linked.has_mother || linked.mother != woman || settler_is_adult(session, entry.child) { child = -1 }
		}
		if husband < 0 && child < 0 { continue }
		first := len(out)
		if husband >= 0 { append(out, residents[husband]); used[husband] = true }
		append(out, woman)
		used[k] = true
		if child >= 0 { append(out, residents[child]); used[child] = true }
		if groups != nil { append(groups, Family_Group{first = first, count = len(out) - first}) }
	}
	for resident, k in residents { if !used[k] { append(out, resident) } }
}

// dwelling_has_room is 0x419c27: a standing dwelling, and the room test
// 0x418820 (already a resident, his spouse is one, he is a child, or fewer
// families than it holds).
dwelling_has_room :: proc(session: ^Job_Session, home, settler: int) -> bool {
	if home < 0 || home >= len(session.workplaces) || session.workplaces[home].destroyed { return false }
	if !house_is_dwelling(session, home) { return false }
	entry := &session.settlers[settler]
	if family_lives_in(session, settler, home) { return true }
	if entry.has_partner && family_lives_in(session, entry.partner, home) { return true }
	if !settler_is_adult(session, settler) { return true }
	return home_families(session, home) < dwelling_capacity(session, home)
}

// family_set_home is set_home (0x413214): he leaves his old home and moves
// in, then his spouse and his linked child follow (each through set_home,
// so they need no room of their own: the spouse and a child always fit).
// The caller checks the player and the room (dwelling_has_room).
family_set_home :: proc(session: ^Job_Session, settler, home: int) {
	if settler < 0 || settler >= len(session.settlers) { return }
	entry := &session.settlers[settler]
	entry.home, entry.has_home = home, true
	if entry.has_partner && entry.partner >= 0 && entry.partner < len(session.settlers) && !family_lives_in(session, entry.partner, home) && !session.settlers[entry.partner].dead {
		family_set_home(session, entry.partner, home)
	}
	if entry.has_child && entry.child >= 0 && entry.child < len(session.settlers) && !family_lives_in(session, entry.child, home) && !session.settlers[entry.child].dead {
		family_set_home(session, entry.child, home)
	}
}

// family_leave_home is leave_home (0x41233f): he gives up his home, and his
// spouse and his linked child leave it too when they lived in the same home.
// A child's link is followed from the mother only [I: the shared H+0xe field
// would name the mother from the child's side; the command is offered for
// adults].
family_leave_home :: proc(session: ^Job_Session, settler: int) {
	if settler < 0 || settler >= len(session.settlers) { return }
	entry := &session.settlers[settler]
	if !entry.has_home { return }
	home := entry.home
	entry.home, entry.has_home = -1, false
	if entry.has_partner && family_lives_in(session, entry.partner, home) { family_leave_home(session, entry.partner) }
	if entry.has_child && !entry.has_mother && family_lives_in(session, entry.child, home) { family_leave_home(session, entry.child) }
}

// family_can_marry is marry's check (0x415163): both alive, the same player,
// both adult, opposite sex, both single.
family_can_marry :: proc(session: ^Job_Session, a, b: int) -> bool {
	if a < 0 || b < 0 || a >= len(session.settlers) || b >= len(session.settlers) || a == b { return false }
	ea, eb := &session.settlers[a], &session.settlers[b]
	if ea.dead || eb.dead || ea.player != eb.player { return false }
	if !settler_is_adult(session, a) || !settler_is_adult(session, b) { return false }
	if settler_is_female(session, a) == settler_is_female(session, b) { return false }
	return !ea.has_partner && !eb.has_partner
}

// family_marry is marry(a, b) (0x415163): both become spouses; the couple
// moves with their families into the chosen home (see the file's comment);
// each forgets the other as an acquaintance; the player's marriage counter
// rises. The pending Goto_Partner (task 25) of both is not built (docs/NEEDS.md
// "Left out"). False when they may not marry.
family_marry :: proc(session: ^Job_Session, a, b: int) -> bool {
	if !family_can_marry(session, a, b) { return false }
	ea, eb := &session.settlers[a], &session.settlers[b]
	ea.partner, ea.has_partner = b, true
	eb.partner, eb.has_partner = a, true
	man := settler_is_male(session, a) ? a : b
	home := -1
	switch {
	case ea.has_home && eb.has_home:
		home = ea.home
		worker := &session.settlers[man]
		if worker.workplace >= 0 && worker.workplace < len(session.workplaces) {
			place := &session.workplaces[worker.workplace]
			ha, hb := &session.workplaces[ea.home], &session.workplaces[eb.home]
			da := cell_distance(ha.x, ha.y, place.x, place.y)
			db := cell_distance(hb.x, hb.y, place.x, place.y)
			if db < da { home = eb.home }
		}
	case ea.has_home: home = ea.home
	case eb.has_home: home = eb.home
	}
	if home >= 0 {
		family_leave_home(session, a)
		family_leave_home(session, b)
		family_set_home(session, a, home)
	}
	needs_forget(&ea.needs, b)
	needs_forget(&eb.needs, a)
	ea.needs.wants_to_marry, eb.needs.wants_to_marry = false, false
	if ea.player >= 0 && ea.player < MAX_JOB_PLAYERS { session.marriages[ea.player] += 1 }
	return true
}

// family_fertile is 0x412adf: alive, an adult woman, no child link, married,
// with a home (a standing one: every placed house is finished; 0x414784
// always passes).
family_fertile :: proc(session: ^Job_Session, settler: int) -> bool {
	if settler < 0 || settler >= len(session.settlers) { return false }
	entry := &session.settlers[settler]
	if entry.dead || !settler_is_adult(session, settler) || !settler_is_female(session, settler) { return false }
	if entry.has_child || !entry.has_partner || !entry.has_home { return false }
	return entry.home >= 0 && entry.home < len(session.workplaces) && !session.workplaces[entry.home].destroyed
}

// family_unlink_child clears the mother/child link on both sides.
family_unlink_child :: proc(session: ^Job_Session, settler: int) {
	if settler < 0 || settler >= len(session.settlers) { return }
	entry := &session.settlers[settler]
	if entry.has_child && entry.child >= 0 && entry.child < len(session.settlers) {
		child := &session.settlers[entry.child]
		if child.has_mother && child.mother == settler { child.mother, child.has_mother = -1, false }
	}
	if entry.has_mother && entry.mother >= 0 && entry.mother < len(session.settlers) {
		mother := &session.settlers[entry.mother]
		if mother.has_child && mother.child == settler { mother.child, mother.has_child = -1, false }
	}
	entry.child, entry.has_child = -1, false
	entry.mother, entry.has_mother = -1, false
}

// family_grown_up: a child who became an adult leaves the home and the
// mother link (0x45a712..0x45a787); the new adult is homeless.
family_grown_up :: proc(session: ^Job_Session, settler: int) {
	if settler < 0 || settler >= len(session.settlers) { return }
	entry := &session.settlers[settler]
	entry.home, entry.has_home = -1, false
	family_unlink_child(session, settler)
}

// job_session_add_baby appends the baby (0x415506): job 4 or 5 of the
// mother's player at (x, y), linked to the mother if she still has no child
// link, living in her home, with the six random characteristic points. It
// returns his index, -1 when the job is unknown. The caller gives him needs
// and a walker (economy_add_settler).
job_session_add_baby :: proc(session: ^Job_Session, mother, job, x, y: int) -> int {
	if mother < 0 || mother >= len(session.settlers) { return -1 }
	if _, known := job_type_for(&session.book, job); !known { return -1 }
	player := session.settlers[mother].player
	source := session.next_source
	session.next_source += 1
	baby := Job_Settler{source = source, player = player, x = x, y = y, workplace = -1, place = JOB_WORKPLACE_PLACES, life = SETTLER_FULL_LIFE, home = -1, partner = -1, child = -1, mother = -1}
	baby.jobs.job = job
	roll := u32(source + 1) * 2246822519 + 0x27d4eb2f
	baby.jobs.characteristics = needs_roll_characteristics(&roll)
	job_session_name_new_human(session, &baby, &roll)
	append(&session.settlers, baby)
	index := len(session.settlers) - 1
	m := &session.settlers[mother]
	if !m.has_child {
		m.child, m.has_child = index, true
		session.settlers[index].mother, session.settlers[index].has_mother = mother, true
	}
	if m.has_home { session.settlers[index].home, session.settlers[index].has_home = m.home, true }
	if player >= 0 && player < MAX_JOB_PLAYERS { session.births[player] += 1 }
	return index
}
