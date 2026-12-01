package cultures

import "core:fmt"

// The original draws a person in three layers with one bob index and one draw
// position: the animation's body, then `Overlay_Head_NN`, then `Overlay_Cap_NN`
// (0x41357d-0x413b95, lookups 0x414c5b-0x414ca9). Every layer uses its own BMD
// hotspot and the person's own colour table.
//
// A person keeps three bytes: head (+0x3c), cap (+0x3d) and job hat (+0x3e),
// 255 meaning none (set at creation, 0x4115a9). The cap drawn is the job hat
// when there is one, else the cap (0x41369b).
//
//  - Head and cap are rolled once, when the person is created (0x411727), from
//    the tribe's `OverlayRange <category> <min> <max>` lines. For men the cap is
//    mostly hair; women wear a headscarf.
//  - The job hat follows the creature type (0x45c09d): soldiers, scouts and
//    masters wear one. It is recomputed when the type changes.
//
// The overlay libraries are not named per animation: the original's compiler
// tries `Overlay_Head_%2.2d` 0-26 and `Overlay_Cap_%2.2d` 0-15 (0x401b10) and
// loads each one that exists.

OVERLAY_NONE :: 255
OVERLAY_HEADS :: 27
OVERLAY_CAPS :: 16
// Thirteen OverlayRange categories (memset at 0x407e9f).
OVERLAY_CATEGORIES :: 13

// OverlayRange categories read by 0x411727 and 0x45c09d. Categories 4 and 12
// are never read.
OVERLAY_MAN_HEAD :: 0
OVERLAY_WOMAN_HEAD :: 1
OVERLAY_BOY_HEAD :: 2
OVERLAY_GIRL_HEAD :: 3
OVERLAY_MAN_CAP :: 5
OVERLAY_WOMAN_CAP :: 6
OVERLAY_SCOUT_HAT :: 7
OVERLAY_MASTER_HAT :: 8
// Soldier hats are this plus soldier_class.
OVERLAY_SOLDIER_HAT :: 9

// MasterType bits job_rules.odin does not name.
MASTER_TYPE_FEMALE :: 8
MASTER_TYPE_MASTER :: 64

// Whether people placed by a mission script wear their job hat from the start.
// Creation sets the hat (0x4115cb -> 0x412945) and then clears it again when it
// rolls the head (0x411744), so a placed master or soldier seems bare until his
// type changes. That reading is static only; a capture of the original's c1_01
// scout_trainee at cell (220,145) would settle it.
PLACED_PEOPLE_WEAR_JOB_HAT :: false

Overlay_Range :: struct {
	min, max: u8,
}

OVERLAY_RANGE_NONE :: Overlay_Range{OVERLAY_NONE, OVERLAY_NONE}

// overlay_pick is 0x4081b1: none when the category's max is 255, else
// min + r mod (max - min + 1).
overlay_pick :: proc(ranges: ^[OVERLAY_CATEGORIES]Overlay_Range, category: int, r: u32) -> u8 {
	if ranges == nil || category < 0 || category >= OVERLAY_CATEGORIES { return OVERLAY_NONE }
	range_ := ranges[category]
	if range_.max == OVERLAY_NONE { return OVERLAY_NONE }
	span := u32(range_.max) - u32(range_.min) + 1
	if span == 0 { return range_.min }
	return u8(u32(range_.min) + r % span)
}

// roll_person_overlays is 0x411727: a man draws head, cap and a 20% chance of
// no cap; a woman draws head and cap; a child draws a head only; a baby wears
// nothing. Each draw happens even when its category is none, so the draw count
// depends only on the person. `ranges` is nil for a person without a tribe
// (0x412d14), who gets nothing and draws nothing.
roll_person_overlays :: proc(flags: int, ranges: ^[OVERLAY_CATEGORIES]Overlay_Range, rng: ^Person_Rng) -> (head, cap: u8) {
	head, cap = OVERLAY_NONE, OVERLAY_NONE
	if ranges == nil { return }
	young := flags & (MASTER_TYPE_CHILD | MASTER_TYPE_BABY) != 0
	switch {
	case flags & MASTER_TYPE_MALE != 0 && !young:
		head = overlay_pick(ranges, OVERLAY_MAN_HEAD, person_rng_next(rng))
		cap = overlay_pick(ranges, OVERLAY_MAN_CAP, person_rng_next(rng))
		// 0x41177b-0x41178c
		if person_rng_next(rng) % 100 < 20 { cap = OVERLAY_NONE }
	case flags & MASTER_TYPE_FEMALE != 0 && !young:
		head = overlay_pick(ranges, OVERLAY_WOMAN_HEAD, person_rng_next(rng))
		cap = overlay_pick(ranges, OVERLAY_WOMAN_CAP, person_rng_next(rng))
	case flags & MASTER_TYPE_CHILD != 0:
		category := OVERLAY_GIRL_HEAD
		if flags & MASTER_TYPE_PERSON_MASK == MASTER_TYPE_MALE | MASTER_TYPE_CHILD { category = OVERLAY_BOY_HEAD }
		head = overlay_pick(ranges, category, person_rng_next(rng))
	}
	return
}

// regrow_person_overlays keeps head and cap across a change of creature type,
// except growing up (baby -> child 0x45a6dc, child -> adult 0x45a7ea), which
// rolls them again (0x411727): a baby gets a head and a child's head gives way
// to an adult's. The new roll draws from a stream of its own per source and age.
regrow_person_overlays :: proc(old_flags, new_flags, source: int, ranges: ^[OVERLAY_CATEGORIES]Overlay_Range, head, cap: u8) -> (u8, u8) {
	young :: MASTER_TYPE_CHILD | MASTER_TYPE_BABY
	if old_flags & young == new_flags & young { return head, cap }
	rng := person_rng_seed(person_overlays_seed(source) ~ u64(new_flags & young + 1) * 0x9e3779b97f4a7c15)
	return roll_person_overlays(new_flags, ranges, &rng)
}

// soldier_class is 0x40303e: the second and third soldier, spearman and archer
// ranks wear the later soldier hats.
soldier_class :: proc(master_job: int) -> int {
	switch master_job {
	case 43, 80, 83, 86: return 1
	case 81, 84, 87:     return 2
	}
	return 0
}

// job_hat_overlay is 0x45c09d: soldiers by rank, the scout (jobs 30 and 73,
// 0x403027) and masters. The pick always uses r = 1, so a hat is the
// category's first cap or its second. `ranges` is nil without a tribe.
job_hat_overlay :: proc(flags, master_job: int, ranges: ^[OVERLAY_CATEGORIES]Overlay_Range) -> u8 {
	if ranges == nil { return OVERLAY_NONE }
	switch {
	case flags & MASTER_TYPE_SOLDIER != 0:
		return overlay_pick(ranges, OVERLAY_SOLDIER_HAT + soldier_class(master_job), 1)
	case master_job == 30 || master_job == 73:
		return overlay_pick(ranges, OVERLAY_SCOUT_HAT, 1)
	case flags & MASTER_TYPE_MASTER != 0:
		return overlay_pick(ranges, OVERLAY_MASTER_HAT, 1)
	}
	return OVERLAY_NONE
}

// overlay_library_name names an overlay library as the original's compiler
// does (format strings at 0x4aa4c8 and 0x4aa4b4).
overlay_library_name :: proc(head: bool, index: int) -> string {
	return head ? fmt.tprintf("Overlay_Head_%02d", index) : fmt.tprintf("Overlay_Cap_%02d", index)
}

// The other tribes' head art covers only what the original has them do: the
// Inuit head 09 and 10 (each a whole fur parka, as large as the body) and the
// Native American 11 and 12 have no frames for most Viking work and carry
// animations, the Maya 13 and 14 for a few crafts [D, head coverage probe,
// docs/research/rendering/head_fallback.md]. This engine gives those tribes the
// Viking tree (docs/JOB_SYSTEM.md), so their people play those animations, and
// the original's renderer, which skips a missing overlay frame (0x484760),
// would show them headless and, for the Inuit, coatless. Where a person's own
// head has no frame, head_source (engine design) draws:
//
//  1. his own head at the matching frame of his plain walk, for a carry or tool
//     walk whose head sits where the plain walk's does: a reference head (the
//     first of his substitutes with both frames) may move at most
//     HEAD_DONOR_SHIFT pixels between the two. The men's carry walks pass (0-2);
//     the women's pots and box walks, the load on the head, do not (10-13);
//  2. else the first of his substitutes with a frame there.
//
// The Viking heads keep the original's gaps (the baker and potter frames some
// lack are its own authoring): they have no substitutes.
HEAD_DONOR_SHIFT :: 2

// head_substitutes lists the heads drawn for a head without a frame, in order:
// the tribe's other heads of his kind first, then Viking heads chosen by look.
// Through an Inuit colour table head 04 draws a brown hood, the closest to the
// parka; the Maya heads' black hair and headband suit the Native Americans.
head_substitutes :: proc(head: int) -> []u8 {
	@(static, rodata) inuit_man := [?]u8{4, 3, 2, 1, 0}
	@(static, rodata) inuit_woman := [?]u8{6, 17}
	@(static, rodata) native_man := [?]u8{11, 12, 13, 14, 4, 3, 2, 1, 0}
	@(static, rodata) maya_man := [?]u8{13, 14, 4, 3, 2, 1, 0}
	@(static, rodata) other_woman := [?]u8{17, 6}
	@(static, rodata) boy := [?]u8{7}
	@(static, rodata) girl := [?]u8{8}
	switch head {
	case 9:      return inuit_man[:]
	case 10:     return inuit_woman[:]
	case 11, 12: return native_man[:]
	case 13, 14: return maya_man[:]
	case 15:     return boy[:]
	case 16:     return girl[:]
	case 17:     return other_woman[:]
	}
	return nil
}

// Head_Sprite_Lookup is a head's sprite for a bob, false when the head's
// library has no frame there.
Head_Sprite_Lookup :: #type proc(data: rawptr, head, bob: int) -> (^Sprite, bool)

// head_source is the head and bob a person's head layer shows on a body bob.
// donor_bob is the matching frame of his plain walk, -1 when the animation is
// no carry or tool walk. Without any frame it returns the head and bob as
// they are, which draw nothing, as in the original.
head_source :: proc(head, bob, donor_bob: int, lookup: Head_Sprite_Lookup, data: rawptr) -> (int, int) {
	if _, own := lookup(data, head, bob); own { return head, bob }
	substitutes := head_substitutes(head)
	if donor_bob >= 0 {
		if _, own_donor := lookup(data, head, donor_bob); own_donor {
			for reference in substitutes {
				here, here_ok := lookup(data, int(reference), bob)
				there, there_ok := lookup(data, int(reference), donor_bob)
				if !here_ok || !there_ok { continue }
				if abs(here.hotspot_x - there.hotspot_x) <= HEAD_DONOR_SHIFT && abs(here.hotspot_y - there.hotspot_y) <= HEAD_DONOR_SHIFT {
					return head, donor_bob
				}
				break
			}
		}
	}
	for substitute in substitutes {
		if _, ok := lookup(data, int(substitute), bob); ok { return int(substitute), bob }
	}
	return head, bob
}

// person_overlays_seed seeds a stream apart from the colour draws, so rolling
// overlays leaves every colour as it was. The original draws both from one
// global generator (0x41be55), whose order is not reproduced.
person_overlays_seed :: proc(source: int) -> u64 {
	return person_colors_seed(source) ~ 0x4f564c59
}

// mission_tribe_ids names each player's tribe id from the script's StartUp
// `Tribe <player> <id>` commands, as mission_tribe_colors does: an unknown
// tribe is ignored and a player without a command is a Viking (tribe 0). Only
// the six player slots have a tribe (0x412d17); the rest read -1.
mission_tribe_ids :: proc(mission: ^Mission_Definition, tribes: ^Tribe_Set) -> (ids: [MAX_JOB_PLAYERS]int) {
	known :: proc(tribes: ^Tribe_Set, id: int) -> bool {
		for tribe in tribes.tribes {
			if tribe.id == id { return true }
		}
		return false
	}
	viking := known(tribes, 0) ? 0 : -1
	for &id, player in ids { id = player < PLAYER_COLOR_SLOTS ? viking : -1 }
	in_startup := false
	for line in mission.cif.lines {
		if line.kind == 1 {
			in_startup = entry_name_equal(line.text, "StartUp")
			continue
		}
		if !in_startup || line.kind != 2 { continue }
		tokens, count, ok := mission_tokens(line.text)
		if !ok || count != 3 || !entry_name_equal(tokens[0], "Tribe") { continue }
		player, player_ok := mission_int(tokens[1])
		id, id_ok := mission_int(tokens[2])
		if !player_ok || !id_ok || player < 0 || player >= PLAYER_COLOR_SLOTS { continue }
		if known(tribes, id) { ids[player] = id }
	}
	return
}

// mission_overlay_ranges copies each player's tribe OverlayRange table, so the
// tribe set can be released once the mission is loaded.
mission_overlay_ranges :: proc(mission: ^Mission_Definition, tribes: ^Tribe_Set) -> (ranges: [MAX_JOB_PLAYERS][OVERLAY_CATEGORIES]Overlay_Range, has: [MAX_JOB_PLAYERS]bool) {
	for &player in ranges {
		for &range_ in player { range_ = OVERLAY_RANGE_NONE }
	}
	ids := mission_tribe_ids(mission, tribes)
	for id, player in ids {
		if id < 0 { continue }
		for &tribe in tribes.tribes {
			if tribe.id != id { continue }
			ranges[player] = tribe.overlay_ranges
			has[player] = true
			break
		}
	}
	return
}
