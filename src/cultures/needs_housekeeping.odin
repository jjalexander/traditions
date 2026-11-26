package cultures

// A woman keeps house (task 36, 0x457bb2; SPEC R8): with no urgent need and a
// home, she either equips the home (task 38) or brings food home (task 37).
// These procs hold the decisions and the stock changes; the walker's walking
// and waiting stay in economy_tasks.odin, which calls them.
//
// - The choice (0x457c78): r = rand % 3; r in {0, 1} equips the home, r = 2
//   brings food. A pending birth would come first (>= 4 pantry units start it,
//   fewer always bring food); births are not modelled, so that branch is left
//   out.
// - Equip (task 38, 0x458b8d): from a random start index into (furniture 17,
//   crockery 18, oil 25), the first item the home lacks (wear 0). Nothing
//   missing: the task fails at once. She fetches one from wherever it is
//   stocked (0x453da6: a store or a producer's outgoing row, e.g. the temple's
//   oil), carries it home and installs it (0x41a551: wear 40; oil lights the
//   Sacred Fire). Only this task installs oil: the druid does not deliver it.
// - Bring food (task 37, 0x457c86): she walks home first (Goto_Home), then
//   task 9's search checks the pantry: full (stored >= the row's capacity,
//   0x419b44) fails the task, so no food run. Otherwise one food from the
//   nearest house holding it within her WalkRange becomes 2 pantry units, 4
//   with crockery (0x457d48); the deposit does not clamp (0x41a1b9), so she
//   overfills by at most one delivery [V, O].
// - A failed task 36 runs the failed-root-task handler (economy_needs.odin):
//   inside a house she steps out, else the social check, else a 1-in-4 talk,
//   else Waiting. A homeless woman's task 36 fails at once, which is how she
//   comes to talk. Message 8 (a homeless woman finding a free home) is not
//   modelled.
// - Berry gathering for the pantry (task 9 at a bush, [I] in the research) is
//   not modelled: her sources are houses.

Housework_Kind :: enum u8 {
	None,
	// Task 37.
	Bring_Food,
	// Task 38.
	Equip,
}

Housework_Phase :: enum u8 {
	Idle,
	// Task 37's first walk home, before the room check.
	Home_First,
	// Walking to the source's door.
	To_Source,
	// Walking home with the good.
	To_Home,
}

Housework :: struct {
	kind:   Housework_Kind,
	phase:  Housework_Phase,
	good:   int,
	source: int,
	home:   int,
	// She carries the good.
	carry:  bool,
	// A husband's food run for a birth order (task_birth_help): he goes back
	// to the birth when it ends or fails, never to housework.
	for_birth: bool,
}

// The equip order of task 38's item table (furniture, crockery, oil).
HOUSEWORK_ITEMS :: [3]int{GOOD_FURNITURE, GOOD_CROCKERY, GOOD_OIL}

// housework_keeper: an adult woman with a home keeps house (0x457bb2).
housework_keeper :: proc(session: ^Job_Session, settler: int) -> bool {
	if settler < 0 || settler >= len(session.settlers) { return false }
	entry := &session.settlers[settler]
	if entry.dead || !entry.has_home { return false }
	p := needs_profile(session, settler)
	return profile_human(p) && profile_female(p) && !profile_child(p) && !profile_baby(p)
}

// housework_missing_item is task 38's pick: from `start`, the first of
// furniture, crockery and oil the home lacks; false when it has all three.
housework_missing_item :: proc(comfort: ^House_Comfort, start: int) -> (good: int, ok: bool) {
	items := HOUSEWORK_ITEMS
	for k in 0 ..< len(items) {
		good = items[(start + k) % len(items)]
		item, _ := home_item_for_good(good)
		if comfort.items[item] == 0 { return good, true }
	}
	return 0, false
}

// housework_choose is task 36's choice for a housekeeper; `roll` stands for
// the original's two rand() calls. Kind None: nothing to do now (the task
// failed at once), and the caller waits housework_retry_seconds.
housework_choose :: proc(world: ^Needs_World, session: ^Job_Session, settler: int, roll: u32) -> (kind: Housework_Kind, good: int) {
	if !housework_keeper(session, settler) { return .None, 0 }
	home := session.settlers[settler].home
	if home >= len(world.comfort) { return .None, 0 }
	if roll % 3 == 2 { return .Bring_Food, GOOD_FOOD }
	item, ok := housework_missing_item(&world.comfort[home], int((roll / 3) % 3))
	if !ok { return .None, 0 }
	return .Equip, item
}

// housework_begin chooses her errand (task 36). Bring food away from home
// first walks home (phase Home_First); otherwise the source is found and its
// good promised (housework_find_source) and she walks to
// economy.doors[work.source]. False: task 36 failed (nothing missing, a full
// pantry, no source in reach).
// With force_food (a birth order with too few pantry units, 0x457bd5) she
// brings food whatever the roll.
housework_begin :: proc(economy: ^Economy, session: ^Job_Session, settler: int, roll: u32, from_x, from_y: int, at_home: bool, force_food := false) -> (work: Housework, ok: bool) {
	kind, good := housework_choose(&economy.needs, session, settler, roll)
	if force_food && housework_keeper(session, settler) { kind, good = .Bring_Food, GOOD_FOOD }
	if kind == .None { return {}, false }
	work = Housework{kind = kind, phase = .Home_First, good = good, source = -1, home = session.settlers[settler].home}
	if kind == .Bring_Food && !at_home { return work, true }
	if !housework_find_source(economy, session, settler, &work, from_x, from_y) { return {}, false }
	return work, true
}

// housework_find_source finds and promises the good's source: the nearest
// house of her player holding it within her WalkRange for food, her
// JobWalkRange for an item (0x453ddf) [I: which field is which]. For food it
// first checks the pantry's room (0x419b44): full fails.
housework_find_source :: proc(economy: ^Economy, session: ^Job_Session, settler: int, work: ^Housework, from_x, from_y: int) -> bool {
	if work.home < 0 || work.home >= len(economy.stocks) { return false }
	if work.kind == .Bring_Food && stock_full(&economy.stocks[work.home], GOOD_FOOD) { return false }
	anim := needs_animation(&economy.needs, session, settler)
	reach := work.kind == .Bring_Food ? anim.walk_range_steps : anim.job_range_steps
	source := nearest_supply_within(economy, session, session.settlers[settler].player, work.good, work.home, from_x, from_y, reach)
	if source < 0 { return false }
	economy.stocks[source].promised_out[work.good] += 1
	work.source = source
	work.phase = .To_Source
	return true
}

// housework_take is her arrival at the source's door, after the pick-up
// (housework_take_seconds): she takes the promised good and heads home. False
// when it was gone; the errand is then over.
housework_take :: proc(economy: ^Economy, work: ^Housework) -> bool {
	stock := &economy.stocks[work.source]
	stock.promised_out[work.good] = max(stock.promised_out[work.good] - 1, 0)
	if stock_take(stock, work.good, 1) != 1 { work^ = {}; return false }
	work.carry = true
	work.phase = .To_Home
	return true
}

// housework_deliver is her arrival home, after the put-down: food becomes
// pantry units, an item is installed (oil lights the fire). It returns the
// units or items put in and ends the errand.
housework_deliver :: proc(economy: ^Economy, work: ^Housework) -> int {
	put := 0
	if work.carry { put = needs_restock_home(&economy.needs, economy.stocks[:], work.home, work.good, 1) }
	work^ = {}
	return put
}

// housework_cancel drops an errand (she died, or was given a new order): a
// promised good is released; a carried one is lost with her [A: what the
// original does with it is not traced].
housework_cancel :: proc(economy: ^Economy, work: ^Housework) {
	if work.phase == .To_Source && work.source >= 0 && work.source < len(economy.stocks) {
		stock := &economy.stocks[work.source]
		stock.promised_out[work.good] = max(stock.promised_out[work.good] - 1, 0)
	}
	work^ = {}
}

// Seconds at the source door and at home: the measured pick-up and put-down
// at a house door (HOUSE_PICK_UP_TICKS, HOUSE_PUT_DOWN_TICKS; the miller), and
// installing an item [A: taken as the put-down; probe P15].
housework_take_seconds :: proc(config: ^Needs_Config) -> f64 { return config.housework_take_seconds }
housework_put_seconds :: proc(config: ^Needs_Config, work: ^Housework) -> f64 {
	return work.kind == .Equip ? config.housework_install_seconds : config.housework_put_seconds
}
