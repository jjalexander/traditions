package cultures

import "core:fmt"

// Job rules: how a settler takes, learns and changes trades, and how the tribe's
// masters open trades and buildings. Each rule names its evidence:
// [D] read from the installed data (`jobs.odin`), [M] stated by the manual,
// [A] our own approximation where neither says enough.
//
// - Trades are personal [M 11.10.3.1.3]. Any man may take a trade from the
//   civilian's AllowsJobType [D]; a master certificate adds the trades its type
//   allows [D AllowsJobType]. A man holding a certificate never re-takes its
//   trainee job: the master type forbids it [D ForbidsJobType], so the trade is
//   offered in its master form instead [M 14.4.7.6].
// - A trainee job leads to a certificate when it educates a type that forbids
//   it back [D EducatesJobType, ForbidsJobType]; that pairing picks out the 30
//   civil trades and leaves the soldier ranks, merchant and scout without one.
// - Experience grows with work done at a workplace that employs his job
//   [M 11.10.3.1, D Inhabitant]: each completed workshop cycle and each good a
//   gatherer brings home adds his job level's JobEducationValue (0x45b6f8, run
//   from 0x457002 and 0x4571af; production.odin). At 100 a trainee earns the
//   certificate and one bonus point [M 11.10.3.1.2], a master another bonus
//   point [M 11.7.2], and the progress starts again from 0. Changing trade
//   before the certificate loses that experience [M 11.10.3.1 note].
// - School teaches any trade that already has a master in the tribe, needs no
//   prerequisite, and gives no bonus point [M 11.10.3.2, 11.11.4].
// - A house is available to a tribe when the tribe allows it and it is a start
//   house, or the first master of a job has opened it [D JobsAllowsHouse,
//   M 11.10.3.1.4], or every house it needs is available [D HouseNeedsHouses].
//   That last reading follows the technology chart, whose lines into the
//   family houses come from the trades that open their prerequisites
//   [M pp.70-71]; the other reading, that the needed houses must stand, is not
//   modelled. Mission scripts may forbid jobs and houses or allow a house.
// - A workplace takes NumberOfWorkers people whose job it lists as an
//   inhabitant [D], and a workshop with an incoming store takes one carrier
//   besides [M 11.11.2, appendix 16.3; D Stock].
// - Needs follow the job level: food and sleep always, conversation when the
//   level's second Motivate weight is set, religion when the first is
//   [D Motivate, M appendix needs rows].

// Experience that earns a certificate, or a master's next bonus point: the
// progress byte person+0x148 is compared with 100 (0x45b6f8).
EXPERIENCE_PER_CERTIFICATE :: 100
// Seconds a student spends at school before he leaves as a master [A; the
// manual says only "a short time"].
STUDY_SECONDS :: f32(120)
// Points per characteristic [M 11.7.2].
MAX_CHARACTERISTIC :: 10
// The school is a start house that takes students, not workers [D, M 11.11.4].
SCHOOL_HOUSE :: "school_house"
// The deepest chain of HouseNeedsHouses followed before giving up.
MAX_HOUSE_PREREQUISITE_DEPTH :: 8

// MasterType values seen on people [D, meanings read from which types carry them].
MASTER_TYPE_HUMAN :: 2
MASTER_TYPE_MALE :: 4
MASTER_TYPE_CHILD :: 16
MASTER_TYPE_BABY :: 32
MASTER_TYPE_SOLDIER :: 128

MAX_JOB_NUMBER :: 255

// Job_Set holds job numbers 0..MAX_JOB_NUMBER (the installed table uses 0..196).
Job_Set :: struct {
	bits: [4]u64,
}

job_set_has :: proc(set: Job_Set, job: int) -> bool {
	if job < 0 || job > MAX_JOB_NUMBER { return false }
	return set.bits[job / 64] & (u64(1) << uint(job % 64)) != 0
}

job_set_insert :: proc(set: ^Job_Set, job: int) -> bool {
	if job < 0 || job > MAX_JOB_NUMBER { return false }
	set.bits[job / 64] |= u64(1) << uint(job % 64)
	return true
}

job_set_count :: proc(set: Job_Set) -> int {
	count := 0
	for word in set.bits {
		for bit in 0 ..< 64 { if word & (u64(1) << uint(bit)) != 0 { count += 1 } }
	}
	return count
}

Characteristic :: enum {
	Strength,
	Stamina,
	Rhetoric,
	Piety,
}

Need :: enum {
	Food,
	Sleep,
	Conversation,
	Religion,
}

Needs :: bit_set[Need]

Settler_Jobs :: struct {
	job:             int,
	experience:      int,
	certificates:    Job_Set,
	bonus_points:    int,
	characteristics: [Characteristic]int,
	study_job:       int,
	studying:        bool,
	study_seconds:   f32,
}

Tribe_Jobs :: struct {
	tribe:            int,
	mastered:         Job_Set,
	forbidden_jobs:   Job_Set,
	forbidden_houses: [dynamic]string,
	allowed_houses:   [dynamic]string,
}

destroy_tribe_jobs :: proc(tribe: ^Tribe_Jobs) {
	delete(tribe.forbidden_houses)
	delete(tribe.allowed_houses)
	tribe^ = Tribe_Jobs{}
}

Education_Event :: enum {
	None,
	Certificate,
	Bonus_Point,
}

Trade_Option :: struct {
	job:      int,
	depth:    int,
	mastered: bool,
	current:  bool,
}

@(private = "file")
contains_job :: proc(list: []int, job: int) -> bool {
	for entry in list { if entry == job { return true } }
	return false
}

contains_name :: proc(list: []string, name: string) -> bool {
	for entry in list { if entry_name_equal(entry, name) { return true } }
	return false
}

job_type_for :: proc(book: ^Job_Book, job: int) -> (^Job_Type, bool) {
	index, ok := job_type_index(book, job)
	if !ok { return nil, false }
	return &book.types[index], true
}

// job_certificate returns the master job a trainee job leads to: the job it
// educates, when that job's type forbids the trainee job back.
job_certificate :: proc(book: ^Job_Book, trainee: int) -> (int, bool) {
	trainee_type, trainee_ok := job_type_for(book, trainee)
	if !trainee_ok || !trainee_type.has_educates { return 0, false }
	master_type, master_ok := job_type_for(book, trainee_type.educates)
	if !master_ok || !contains_job(master_type.forbids[:], trainee) { return 0, false }
	return trainee_type.educates, true
}

// job_trainee returns the trainee job whose certificate is `master`.
job_trainee :: proc(book: ^Job_Book, master: int) -> (int, bool) {
	master_type, ok := job_type_for(book, master)
	if !ok { return 0, false }
	for trainee in master_type.forbids {
		if certificate, certificate_ok := job_certificate(book, trainee); certificate_ok && certificate == master {
			return trainee, true
		}
	}
	return 0, false
}

job_is_master :: proc(book: ^Job_Book, job: int) -> bool {
	_, ok := job_trainee(book, job)
	return ok
}

// job_takes_trades reports whether people of this job may be given a trade:
// grown human men who are not soldiers. Women and children take none [M 11.9].
job_takes_trades :: proc(book: ^Job_Book, job: int) -> bool {
	job_type, ok := job_type_for(book, job)
	if !ok { return false }
	adult_man := MASTER_TYPE_HUMAN | MASTER_TYPE_MALE
	barred := MASTER_TYPE_CHILD | MASTER_TYPE_BABY | MASTER_TYPE_SOLDIER
	return job_type.flags & adult_man == adult_man && job_type.flags & barred == 0
}

// tribe_permits_job: the tribe's AllowedJobs ranges include the job and the
// mission has not forbidden it.
tribe_permits_job :: proc(book: ^Job_Book, tribe: ^Tribe_Jobs, job: int) -> bool {
	if job_set_has(tribe.forbidden_jobs, job) { return false }
	description, ok := find_tribe(book, tribe.tribe)
	if !ok { return false }
	for range in description.allowed_jobs {
		if job >= range.first && job <= range.last { return true }
	}
	return false
}

// settler_may_learn: a trainee job the settler may take by changing trade.
settler_may_learn :: proc(book: ^Job_Book, tribe: ^Tribe_Jobs, settler: ^Settler_Jobs, trainee: int) -> bool {
	if !job_takes_trades(book, settler.job) || !tribe_permits_job(book, tribe, trainee) { return false }
	if _, known := job_type_for(book, trainee); !known { return false }
	if master, has_master := job_certificate(book, trainee); has_master && job_set_has(settler.certificates, master) { return false }
	opened := false
	if civilian, ok := job_type_for(book, CIVILIAN_JOB); ok && contains_job(civilian.allows[:], trainee) { opened = true }
	for word, w in settler.certificates.bits {
		if word == 0 { continue }
		for bit in 0 ..< 64 {
			if word & (u64(1) << uint(bit)) == 0 { continue }
			held, held_ok := job_type_for(book, w * 64 + bit)
			if !held_ok { continue }
			if contains_job(held.forbids[:], trainee) { return false }
			if contains_job(held.allows[:], trainee) { opened = true }
		}
	}
	return opened
}

// tribe_trade_open: the trade is open to the tribe, either from the start or
// because the tribe has a master of the job that allows it. The technology
// chart lights these [M 14.2.10].
tribe_trade_open :: proc(book: ^Job_Book, tribe: ^Tribe_Jobs, trainee: int) -> bool {
	if !tribe_permits_job(book, tribe, trainee) { return false }
	if civilian, ok := job_type_for(book, CIVILIAN_JOB); ok && contains_job(civilian.allows[:], trainee) { return true }
	for word, w in tribe.mastered.bits {
		if word == 0 { continue }
		for bit in 0 ..< 64 {
			if word & (u64(1) << uint(bit)) == 0 { continue }
			if master, master_ok := job_type_for(book, w * 64 + bit); master_ok && contains_job(master.allows[:], trainee) { return true }
		}
	}
	return false
}

// tribe_obtainable returns the tribe's state as it would be once every trade it
// can still reach has a master: starting from its masters, each open trade adds
// its certificate until nothing changes. Mission forbids stay in force, so the
// result names what the mission can still give. The returned value shares the
// tribe's forbid and allow lists; it is not destroyed separately.
tribe_obtainable :: proc(book: ^Job_Book, tribe: ^Tribe_Jobs) -> Tribe_Jobs {
	reach := tribe^
	tree := make([dynamic]Trade_Option)
	defer delete(tree)
	job_trade_order(book, &tree)
	for changed := true; changed; {
		changed = false
		for node in tree {
			master, has_master := job_certificate(book, node.job)
			if !has_master || job_set_has(reach.mastered, master) || !tribe_trade_open(book, &reach, node.job) { continue }
			job_set_insert(&reach.mastered, master)
			changed = true
		}
	}
	return reach
}

// job_trade_order lists trainee jobs in technology-tree order: the civilian's
// trades in file order, each followed by the trades its master allows, so an
// advanced trade sits below the one it builds on [M 14.4.7.6].
job_trade_order :: proc(book: ^Job_Book, order: ^[dynamic]Trade_Option) {
	civilian, ok := job_type_for(book, CIVILIAN_JOB)
	if !ok { return }
	visited: Job_Set
	for trainee in civilian.allows { append_trade_branch(book, order, &visited, trainee, 0) }
}

@(private = "file")
append_trade_branch :: proc(book: ^Job_Book, order: ^[dynamic]Trade_Option, visited: ^Job_Set, trainee: int, depth: int) {
	if job_set_has(visited^, trainee) || !job_set_insert(visited, trainee) { return }
	append(order, Trade_Option{job = trainee, depth = depth})
	master, has_master := job_certificate(book, trainee)
	if !has_master { return }
	master_type, master_ok := job_type_for(book, master)
	if !master_ok { return }
	for next in master_type.allows { append_trade_branch(book, order, visited, next, depth + 1) }
}

// trade_options fills the settler's Change Trade list: civilian first, then the
// tree, keeping trades he may learn (as the trainee job), trades he has
// mastered (as the master job) and always his current trade [M 14.4.7.6: the
// current trade is shown in gold]. Scripts place trainees of advanced trades
// without the certificate that opens them (a stonemason trainee with no master
// clay-worker), so the current trade is kept even when he could not learn it
// afresh.
trade_options :: proc(book: ^Job_Book, tribe: ^Tribe_Jobs, settler: ^Settler_Jobs, options: ^[dynamic]Trade_Option) {
	clear(options)
	if !job_takes_trades(book, settler.job) { return }
	tree := make([dynamic]Trade_Option)
	defer delete(tree)
	job_trade_order(book, &tree)
	trade_options_in_order(book, tribe, settler, tree[:], options)
}

// trade_options_in_order is trade_options over a job_trade_order list made
// beforehand (it depends on the book alone), for callers that fill many lists.
trade_options_in_order :: proc(book: ^Job_Book, tribe: ^Tribe_Jobs, settler: ^Settler_Jobs, tree: []Trade_Option, options: ^[dynamic]Trade_Option) {
	clear(options)
	if !job_takes_trades(book, settler.job) { return }
	append(options, Trade_Option{job = CIVILIAN_JOB, current = settler.job == CIVILIAN_JOB})
	has_current := settler.job == CIVILIAN_JOB
	for node in tree {
		option := node
		if master, has_master := job_certificate(book, node.job); has_master && job_set_has(settler.certificates, master) {
			option.job = master
			option.mastered = true
		} else if node.job != settler.job && !settler_may_learn(book, tribe, settler, node.job) {
			continue
		}
		option.current = option.job == settler.job
		has_current ||= option.current
		append(options, option)
	}
	if !has_current {
		append(options, Trade_Option{job = settler.job, mastered = job_set_has(settler.certificates, settler.job), current = true})
	}
}

// change_trade gives the settler one of his options. Experience in an unmastered
// trade is lost; certificates and bonus points stay. The caller drops his
// workplace, which no longer fits. Choosing his current trade changes nothing.
change_trade :: proc(book: ^Job_Book, tribe: ^Tribe_Jobs, settler: ^Settler_Jobs, job: int) -> bool {
	if !job_takes_trades(book, settler.job) { return false }
	if job == settler.job { return true }
	allowed := job == CIVILIAN_JOB || job_set_has(settler.certificates, job) || settler_may_learn(book, tribe, settler, job)
	if !allowed { return false }
	settler.job = job
	settler.experience = 0
	settler.studying = false
	return true
}

// The carriers (jobs 60 and 17) are the only jobs at this job level [D].
CARRIER_JOB_LEVEL :: 6
// A workshop takes one carrier besides its workers [M 16.3: "max. 1"].
CARRIERS_PER_WORKSHOP :: 1

job_is_carrier :: proc(book: ^Job_Book, job: int) -> bool {
	job_type, ok := job_type_for(book, job)
	return ok && job_type.level == CARRIER_JOB_LEVEL
}

// house_takes_carrier: a workplace with an incoming store (a `Stock 0` row) for
// workers who are not carriers. Carriers fetch a workplace's raw materials and
// take its goods to a store [M 11.10.5.3]. The houses this picks out are the
// 17 the manual's building list gives "max. 1" carrier (the workshops, the
// bakery, the mill, the brewery and the temple) plus the Maya goldsmith, while
// gatherers' tents, mines and the fruit, mushroom and shepherd huts have none
// [M 16.3, D Stock]. Stores and the barracks list carriers as their own
// inhabitants instead.
house_takes_carrier :: proc(book: ^Job_Book, house: ^House_Jobs) -> bool {
	if !house.has_inputs { return false }
	for job in house.inhabitants {
		if !job_is_carrier(book, job) { return true }
	}
	return false
}

Workplace_Slot :: enum {
	None,
	Worker,
	Carrier,
	Student,
	Visitor,
	// A builder on a building site (occupant role 0x10, 0x4186fe).
	Builder,
}

// workplace_slot is the place a settler of his current job takes in a house:
// a worker when the house employs his job, a carrier when he carries and the
// house takes one, otherwise none.
workplace_slot :: proc(book: ^Job_Book, settler: ^Settler_Jobs, house: ^House_Jobs) -> Workplace_Slot {
	if contains_job(house.inhabitants[:], settler.job) { return .Worker }
	if job_is_carrier(book, settler.job) && house_takes_carrier(book, house) { return .Carrier }
	return .None
}

// settler_fits_workplace: the settler can work in the house, as a worker or as
// its carrier.
settler_fits_workplace :: proc(book: ^Job_Book, settler: ^Settler_Jobs, house: ^House_Jobs) -> bool {
	return workplace_slot(book, settler, house) != .None
}

// grant_certificate records a certificate for the settler and the tribe; the
// first master of a job opens its trades and houses for everyone.
grant_certificate :: proc(tribe: ^Tribe_Jobs, settler: ^Settler_Jobs, master: int) {
	job_set_insert(&settler.certificates, master)
	job_set_insert(&tribe.mastered, master)
	settler.job = master
	settler.experience = 0
}

// settler_work_done adds one completed piece of work (a workshop cycle, a good
// brought home) at a workplace that fits the settler's job (0x45b6f8): his job
// level's JobEducationValue, and at 100 the certificate or a bonus point, with
// the progress back at 0 either way.
settler_work_done :: proc(book: ^Job_Book, tribe: ^Tribe_Jobs, settler: ^Settler_Jobs) -> Education_Event {
	job_type, ok := job_type_for(book, settler.job)
	if !ok || job_type.flags & MASTER_TYPE_SOLDIER != 0 || settler.job == CIVILIAN_JOB { return .None }
	level, level_ok := find_job_level(book, job_type.level)
	if !level_ok { return .None }
	settler.experience += level.education_value
	if settler.experience < EXPERIENCE_PER_CERTIFICATE { return .None }
	settler.bonus_points += 1
	if master, has_master := job_certificate(book, settler.job); has_master {
		grant_certificate(tribe, settler, master)
		settler.experience = 0
		return .Certificate
	}
	settler.experience = 0
	return .Bonus_Point
}

// education_percent is the share of the next threshold reached, for the
// character window's progress bar [M 14.4.5.5].
education_percent :: proc(settler: ^Settler_Jobs) -> int {
	return clamp(settler.experience * 100 / EXPERIENCE_PER_CERTIFICATE, 0, 100)
}

// school_teaches: the tribe has a master of the trade, and the settler does not
// hold it yet [M 11.10.3.2].
school_teaches :: proc(book: ^Job_Book, tribe: ^Tribe_Jobs, settler: ^Settler_Jobs, trainee: int) -> bool {
	if !job_takes_trades(book, settler.job) || !tribe_permits_job(book, tribe, trainee) { return false }
	master, ok := job_certificate(book, trainee)
	return ok && job_set_has(tribe.mastered, master) && !job_set_has(settler.certificates, master)
}

start_study :: proc(book: ^Job_Book, tribe: ^Tribe_Jobs, settler: ^Settler_Jobs, trainee: int) -> bool {
	if !school_teaches(book, tribe, settler, trainee) { return false }
	settler.study_job = trainee
	settler.studying = true
	settler.study_seconds = 0
	return true
}

// settler_study advances a student; at the end he leaves as a master of the
// trade, without a bonus point [M 11.10.3.2].
settler_study :: proc(book: ^Job_Book, tribe: ^Tribe_Jobs, settler: ^Settler_Jobs, seconds: f32) -> Education_Event {
	if !settler.studying { return .None }
	settler.study_seconds += seconds
	if settler.study_seconds < STUDY_SECONDS { return .None }
	settler.studying = false
	master, ok := job_certificate(book, settler.study_job)
	if !ok { return .None }
	grant_certificate(tribe, settler, master)
	return .Certificate
}

study_percent :: proc(settler: ^Settler_Jobs) -> int {
	if !settler.studying { return 0 }
	return clamp(int(settler.study_seconds * 100 / STUDY_SECONDS), 0, 100)
}

spend_bonus_point :: proc(settler: ^Settler_Jobs, characteristic: Characteristic) -> bool {
	if settler.bonus_points <= 0 || settler.characteristics[characteristic] >= MAX_CHARACTERISTIC { return false }
	settler.bonus_points -= 1
	settler.characteristics[characteristic] += 1
	return true
}

// job_needs: food and sleep always; conversation and religion when the job
// level's Motivate weights ask for them. The manual's row for the iron smelting
// works lists no religion (p.57) while the smelter's level carries it; the data
// is followed.
job_needs :: proc(book: ^Job_Book, job: int) -> Needs {
	needs := Needs{.Food, .Sleep}
	job_type, ok := job_type_for(book, job)
	if !ok { return needs }
	level, level_ok := find_job_level(book, job_type.level)
	if !level_ok { return needs }
	if level.motivate[1] > 0 { needs += {.Conversation} }
	if level.motivate[0] > 0 { needs += {.Religion} }
	return needs
}

// Job_Rules_Report summarises what the rules make of a job book: trades with a
// certificate, trades open from the start, trades some job opens and how many
// are opened by exactly one, and how many of a tribe's allowed houses open once
// every certificate is held.
Job_Rules_Report :: struct {
	certificate_trades:   int,
	starting_trades:      int,
	learnable_trades:     int,
	single_source_trades: int,
	unemployed_trades:    int,
	allowed_houses:       int,
	reachable_houses:     int,
}

// job_employed reports whether some house lists the job as an inhabitant. A
// trade no house employs can be taken but never practised at a workplace, so
// it earns no experience here.
job_employed :: proc(book: ^Job_Book, job: int) -> bool {
	for &house in book.houses {
		if contains_job(house.inhabitants[:], job) { return true }
	}
	return false
}

job_rules_report :: proc(book: ^Job_Book, tribe_id: int, print := false) -> Job_Rules_Report {
	report: Job_Rules_Report
	sources: [MAX_JOB_NUMBER + 1]int
	every_master := Tribe_Jobs{tribe = tribe_id}
	for &job_type in book.types {
		if master, ok := job_certificate(book, job_type.job); ok {
			report.certificate_trades += 1
			job_set_insert(&every_master.mastered, master)
		}
		if job_type.job != CIVILIAN_JOB && !job_is_master(book, job_type.job) { continue }
		for trainee in job_type.allows {
			if trainee >= 0 && trainee <= MAX_JOB_NUMBER { sources[trainee] += 1 }
		}
	}
	if civilian, ok := job_type_for(book, CIVILIAN_JOB); ok { report.starting_trades = len(civilian.allows) }
	for count, job in sources {
		if count == 0 { continue }
		report.learnable_trades += 1
		if count == 1 { report.single_source_trades += 1 } else if print {
			fmt.printfln("JOB RULES trade %d is opened by %d jobs", job, count)
		}
		if !job_employed(book, job) {
			report.unemployed_trades += 1
			if print { fmt.printfln("JOB RULES no house employs trade %d", job) }
		}
	}
	if tribe, ok := find_tribe(book, tribe_id); ok {
		for name in tribe.allowed_houses {
			report.allowed_houses += 1
			if house_available(book, &every_master, name) { report.reachable_houses += 1 } else if print {
				fmt.printfln("JOB RULES tribe %d never opens %s", tribe_id, name)
			}
		}
	}
	return report
}

// house_available reports whether the tribe may order the house now.
house_available :: proc(book: ^Job_Book, tribe: ^Tribe_Jobs, name: string) -> bool {
	return house_available_at_depth(book, tribe, name, 0)
}

@(private = "file")
house_available_at_depth :: proc(book: ^Job_Book, tribe: ^Tribe_Jobs, name: string, depth: int) -> bool {
	if depth > MAX_HOUSE_PREREQUISITE_DEPTH || contains_name(tribe.forbidden_houses[:], name) { return false }
	if contains_name(tribe.allowed_houses[:], name) { return true }
	description, ok := find_tribe(book, tribe.tribe)
	if !ok || !contains_name(description.allowed_houses[:], name) { return false }
	if contains_name(description.start_houses[:], name) { return true }
	for unlock in description.house_unlocks {
		if entry_name_equal(unlock.house, name) && job_set_has(tribe.mastered, unlock.job) { return true }
	}
	for prerequisite in description.house_prerequisites {
		if !entry_name_equal(prerequisite.house, name) { continue }
		met := true
		for needed in prerequisite.needs {
			// `HouseNeedsHouses H n h1..hn`: the count is no house.
			if _, is_count := definition_integer(needed); is_count { continue }
			if !house_available_at_depth(book, tribe, needed, depth + 1) { met = false; break }
		}
		if met { return true }
	}
	return false
}
