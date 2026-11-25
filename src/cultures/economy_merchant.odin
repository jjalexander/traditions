package cultures

// The merchant (MasterJob 72; merchants_and_stores.md §2). He has no workplace;
// the player gives him two trading posts (ring commands 23/24: assign, clear)
// and, once both are set, he shuttles between them (task 5, 0x456e6f):
//
// - He walks into the current post (Walk_Merchant_Full, slot 1002, with goods in
//   the cart, else Walk_Merchant_Empty, 1000). On arrival the exchange is
//   instant, with no pick-up or put-down animation (merchant_visit).
// - Unload: every cart slot tagged for this post goes into the store. Under the
//   user's shared room (economy_storage.odin) a good that does not fit STAYS in
//   the cart and is tried again on the next visit here; the original destroys it
//   at its per-good clamp (0x45c9ab, 0x41a1b9), which the user's design rules
//   out.
// - Load for the other post: each empty slot in turn takes the good with the
//   largest shortfall there, need - count (need = max(demand, required),
//   0x45d784; ties to the lowest good id), of which this store holds more than
//   its minimum (0x45d7a2). The cart (10 slots) mixes goods. Ours, by the user's
//   design: the shortfall also counts what the cart already holds for that post
//   and stops at the room the other store has (its limit and its shared room),
//   so he never loads what could not be unloaded; the original loads blind
//   (0x45c7f4 reads no capacity) and loses the excess.
// - Then experience (one JobEducationValue, 0x45b6f8), the other post becomes
//   current, and the next trip starts at once (no wait traced). With nothing
//   wanted he walks back and forth with an empty cart.
//
// Posts: own storage houses only, not already one of his posts. The ring's
// picking (settler_window_ring.md §5) accepts a friendly store (same player or
// attitude >= 70) that is a storage building and not already a post; posts at
// another tribe's store and the whole trade mode (agreements, store offers,
// foreign exchange, demand 20 for the payment good) are left out, so which
// foreign houses may be picked stays the open question of
// merchants_and_stores.md §2.1.

MERCHANT_CART_SLOTS :: 10
MERCHANT_NO_POST :: -1

Merchant :: struct {
	// The two posts (workplaces), MERCHANT_NO_POST for none.
	posts:   [2]int,
	// Index (0/1) of the post he goes to next.
	current: int,
	// Per slot: the good, -1 for empty, and the post index it is for.
	cart:    [MERCHANT_CART_SLOTS]int,
	tag:     [MERCHANT_CART_SLOTS]int,
	// Successful visits.
	visits:  int,
}

merchant_empty :: proc() -> Merchant {
	m := Merchant{posts = {MERCHANT_NO_POST, MERCHANT_NO_POST}}
	for &slot in m.cart { slot = -1 }
	return m
}

Merchant_Post_Result :: enum {
	Assigned,
	Not_A_Merchant,
	Bad_Slot,
	Not_A_Store,
	Not_Own,
	Already_A_Post,
}

// economy_merchant is a settler's merchant record, made on first use; nil for
// a settler outside the session.
economy_merchant :: proc(economy: ^Economy, settler: int) -> ^Merchant {
	if settler < 0 { return nil }
	for len(economy.merchants) <= settler { append(&economy.merchants, merchant_empty()) }
	return &economy.merchants[settler]
}

// economy_merchant_posts reads a settler's posts without making a record.
economy_merchant_posts :: proc(economy: ^Economy, settler: int) -> [2]int {
	if settler < 0 || settler >= len(economy.merchants) { return {MERCHANT_NO_POST, MERCHANT_NO_POST} }
	return economy.merchants[settler].posts
}

merchant_has_posts :: proc(m: ^Merchant) -> bool {
	return m.posts[0] >= 0 && m.posts[1] >= 0
}

merchant_cart_used :: proc(m: ^Merchant) -> int {
	used := 0
	for good in m.cart { if good >= 0 { used += 1 } }
	return used
}

// settler_is_merchant: the merchant's job (MasterJob 72, 0x41264d).
settler_is_merchant :: proc(session: ^Job_Session, settler: int) -> bool {
	return settler >= 0 && settler < len(session.settlers) && session.settlers[settler].jobs.job == JOB_MERCHANT && !session.settlers[settler].dead
}

// economy_merchant_assign_post sets a post (command 23, 0x42d352): the house
// must be one of the merchant's player's storage buildings, standing, and not
// already one of his posts.
economy_merchant_assign_post :: proc(economy: ^Economy, session: ^Job_Session, settler, slot, workplace: int) -> Merchant_Post_Result {
	if !settler_is_merchant(session, settler) { return .Not_A_Merchant }
	if slot < 0 || slot > 1 { return .Bad_Slot }
	if workplace < 0 || workplace >= len(session.workplaces) || workplace >= len(economy.stocks) { return .Not_A_Store }
	place := &session.workplaces[workplace]
	if place.destroyed || !economy.stocks[workplace].storage { return .Not_A_Store }
	if place.player != session.settlers[settler].player { return .Not_Own }
	m := economy_merchant(economy, settler)
	if m.posts[0] == workplace || m.posts[1] == workplace { return .Already_A_Post }
	m.posts[slot] = workplace
	return .Assigned
}

// economy_merchant_clear_post clears a post (command 24, 0x42d3dd). The cart
// keeps its goods, tagged by post index.
economy_merchant_clear_post :: proc(economy: ^Economy, settler, slot: int) -> bool {
	if settler < 0 || settler >= len(economy.merchants) || slot < 0 || slot > 1 { return false }
	m := &economy.merchants[settler]
	if m.posts[slot] < 0 { return false }
	m.posts[slot] = MERCHANT_NO_POST
	return true
}

// economy_merchants_forget_post removes a fallen house from every merchant's
// posts (0x45c382).
economy_merchants_forget_post :: proc(economy: ^Economy, workplace: int) {
	for &m in economy.merchants {
		for &post in m.posts { if post == workplace { post = MERCHANT_NO_POST } }
	}
}

// merchant_unload puts every slot tagged for the post into its store; what does
// not fit stays in the cart. Returns how many went in.
merchant_unload :: proc(m: ^Merchant, here: ^House_Stock, post: int, counts: ^Economy_Counts = nil) -> int {
	moved := 0
	for &good, slot in m.cart {
		if good < 0 || m.tag[slot] != post { continue }
		if stock_add(here, good, 1) != 1 { continue }
		if counts != nil { counts.merchant_moved[good] += 1 }
		good = -1
		moved += 1
	}
	return moved
}

// merchant_load fills the empty slots for the other post, one unit at a time,
// by the largest shortfall there (lowest good id on ties), from goods this
// store holds above its minimum, up to the other store's room. Returns how
// many it loaded.
merchant_load :: proc(m: ^Merchant, here, there: ^House_Stock, other: int) -> int {
	short: [STORAGE_GOOD_TYPES]int
	room: [STORAGE_GOOD_TYPES]int
	shared := there.total - store_used(there)
	for g in 0 ..< STORAGE_GOOD_TYPES { shared -= there.promised_in[g] }
	for g in 0 ..< STORAGE_GOOD_TYPES {
		short[g] = store_need(there, g) - stock_units(there, g)
		room[g] = store_limit(there, g) - stock_units(there, g) - there.promised_in[g]
	}
	for good, slot in m.cart {
		if good < 0 || m.tag[slot] != other { continue }
		short[good] -= 1
		room[good] -= 1
		shared -= 1
	}
	loaded := 0
	for &good, slot in m.cart {
		if good >= 0 { continue }
		if shared <= 0 { break }
		best, best_short := -1, 0
		for g in 0 ..< STORAGE_GOOD_TYPES {
			if short[g] <= best_short || room[g] <= 0 || store_takeable(here, g) <= 0 { continue }
			best, best_short = g, short[g]
		}
		if best < 0 { break }
		if stock_take(here, best, 1) != 1 { break }
		good = best
		m.tag[slot] = other
		short[best] -= 1
		room[best] -= 1
		shared -= 1
		loaded += 1
	}
	return loaded
}

// merchant_visit is the haul-mode exchange at the current post (0x45c46b with
// both posts own): unload what is for here, load for the other post. False
// when a post is unset or no store.
merchant_visit :: proc(economy: ^Economy, m: ^Merchant) -> bool {
	if !merchant_has_posts(m) { return false }
	cur := m.current & 1
	other := 1 - cur
	here_index, there_index := m.posts[cur], m.posts[other]
	if here_index >= len(economy.stocks) || there_index >= len(economy.stocks) { return false }
	here, there := &economy.stocks[here_index], &economy.stocks[there_index]
	if !here.storage || !there.storage { return false }
	merchant_unload(m, here, cur, &economy.counts)
	merchant_load(m, here, there, other)
	return true
}
