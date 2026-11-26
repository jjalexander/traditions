package cultures

import "core:fmt"
import "core:strings"

// The player selection (lobby) screen's state (CULTURES_UI_FORMAT.md, Lobby).
// A double-click on a beginner scenario or a free game opens it instead of
// starting the mission: one row per player slot the mission defines, each one
// played by the human or by a computer player. Start gives the setup to the
// mission; the viewer side (viewer_lobby.odin) draws it on the original's
// declared `MP Lobby` screen and runs the computer players live.
//
// The rule is "at most one human": a slot made Human makes the previous human
// a computer, and a Human slot clicked again becomes a computer too, so a
// lobby with every slot Computer is a spectator game (no local player).

Lobby_Slot_Kind :: enum {
	Human,
	Computer,
}

Lobby_Slot :: struct {
	player: int,
	tribe:  int,
	colour: int,
	kind:   Lobby_Slot_Kind,
	// The mission's names for the player (StartUp `NameTribe` / `NameChief`
	// through the map's text file), or lobby_default_name when it gives none;
	// in the lobby's own memory.
	tribe_name: string,
	name:       string,
}

Lobby :: struct {
	active:   bool,
	map_path: string,
	slots:    [PLAYER_COLOR_SLOTS]Lobby_Slot,
	count:    int,
}

// Lobby_Setup is what Start gives the mission: the local player (the human's
// slot) or none, and which players a computer plays.
Lobby_Setup :: struct {
	local_player: int,
	spectator:    bool,
	computer:     [MAX_JOB_PLAYERS]bool,
}

// lobby_default_name names a player whose mission gives no NameChief [A]. The
// original names a lobby computer player by the mission's NameChief
// (0x46acc8, docs/research/combat/data.md §10) and the human by the name typed
// on the MP Player Name screen, which this build has not; the engine shows the
// NameChief for the human too.
lobby_default_name :: proc(player: int) -> string {
	return fmt.aprintf("Player %d", player + 1)
}

// Lobby_Texts is a map's text file (`data_m/<map>txt.cif`): `sn <id> "..."`
// gives text id, and each following `s "..."` the next id (in f_010txt.cif
// `sn 10 "The Sorensens"` is followed by `s "Ejorn Sorens"`, which NameChief
// 0 11 names) [D].
Lobby_Texts :: map[int]string

// lobby_read_texts reads a map text file (parse_definition); the strings
// belong to the definition.
lobby_read_texts :: proc(definition: ^Definition, texts: ^Lobby_Texts) {
	id := -1
	for &section in definition.sections {
		for &field in section.fields {
			switch {
			case field.key == "sn" && len(field.args) == 2:
				value, ok := definition_integer(field.args[0])
				if !ok { id = -1; continue }
				id = value
				texts[id] = field.args[1]
			case field.key == "s" && len(field.args) == 1 && id >= 0:
				id += 1
				texts[id] = field.args[0]
			}
		}
	}
}

// lobby_mission_names reads StartUp `NameTribe <player> <text>` and
// `NameChief <player> <text>`: the text ids of each player's tribe and chief.
lobby_mission_names :: proc(mission: ^Mission_Definition) -> (tribe_text, chief_text: [MAX_JOB_PLAYERS]int) {
	for &id in tribe_text { id = -1 }
	for &id in chief_text { id = -1 }
	in_startup := false
	for line in mission.cif.lines {
		if line.kind == 1 {
			in_startup = entry_name_equal(line.text, "StartUp")
			continue
		}
		if !in_startup || line.kind != 2 { continue }
		tokens, count, ok := mission_tokens(line.text)
		if !ok || count != 3 { continue }
		is_tribe := entry_name_equal(tokens[0], "NameTribe")
		if !is_tribe && !entry_name_equal(tokens[0], "NameChief") { continue }
		player, player_ok := mission_int(tokens[1])
		id, id_ok := mission_int(tokens[2])
		if !player_ok || !id_ok || player < 0 || player >= MAX_JOB_PLAYERS { continue }
		if is_tribe { tribe_text[player] = id } else { chief_text[player] = id }
	}
	return
}

// lobby_mission_players lists the players the mission gives people or houses,
// below the six slots the original keeps (PLAYER_COLOR_SLOTS). Animals belong
// to no player (SetCreature 255) and so make no slot.
lobby_mission_players :: proc(mission: ^Mission_Definition) -> (present: [PLAYER_COLOR_SLOTS]bool) {
	for creature in mission.creatures {
		if creature.player >= 0 && creature.player < PLAYER_COLOR_SLOTS { present[creature.player] = true }
	}
	for house in mission.houses {
		if house.player >= 0 && house.player < PLAYER_COLOR_SLOTS { present[house.player] = true }
	}
	return
}

// lobby_mission_tribes reads StartUp `Tribe <player> <tribe>` as the job
// session does (read_job_commands): a later command overwrites an earlier one
// and a player without one keeps tribe 0. Unknown tribe ids are not checked
// here; the lobby only shows them.
lobby_mission_tribes :: proc(mission: ^Mission_Definition) -> (tribes: [MAX_JOB_PLAYERS]int) {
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
		tribe, tribe_ok := mission_int(tokens[2])
		if !player_ok || !tribe_ok || player < 0 || player >= MAX_JOB_PLAYERS { continue }
		tribes[player] = tribe
	}
	return
}

// lobby_from_mission makes the lobby of a mission: its slots in player order,
// tribe, colour and names from the script and the map's text file (`texts`,
// may be nil), slot 0 Human and the rest Computer. A player without a
// NameTribe shows his tribe kind (tribe_display_name), one without a NameChief
// lobby_default_name.
lobby_from_mission :: proc(lobby: ^Lobby, mission: ^Mission_Definition, map_path: string, texts: ^Lobby_Texts = nil) {
	destroy_lobby(lobby)
	present := lobby_mission_players(mission)
	tribes := lobby_mission_tribes(mission)
	colors := mission_player_colors(mission)
	tribe_text, chief_text := lobby_mission_names(mission)
	lobby.active = true
	lobby.map_path = strings.clone(map_path)
	for p in 0 ..< PLAYER_COLOR_SLOTS {
		if !present[p] { continue }
		slot := Lobby_Slot{player = p, tribe = tribes[p], colour = player_colour(colors, p)}
		slot.kind = lobby.count == 0 ? .Human : .Computer
		tribe_name, chief_name: string
		tribe_found, chief_found: bool
		if texts != nil {
			tribe_name, tribe_found = texts[tribe_text[p]]
			chief_name, chief_found = texts[chief_text[p]]
		}
		slot.tribe_name = tribe_found ? strings.clone(tribe_name) : strings.clone(tribe_display_name(slot.tribe))
		slot.name = chief_found ? strings.clone(chief_name) : lobby_default_name(p)
		lobby.slots[lobby.count] = slot
		lobby.count += 1
	}
}

destroy_lobby :: proc(lobby: ^Lobby) {
	delete(lobby.map_path)
	for i in 0 ..< lobby.count {
		delete(lobby.slots[i].name)
		delete(lobby.slots[i].tribe_name)
	}
	lobby^ = Lobby{}
}

// lobby_cycle is a click on a slot's type icon: Computer becomes Human (the
// previous human becomes a computer) and Human becomes Computer. The names
// stay: they are the mission's.
lobby_cycle :: proc(lobby: ^Lobby, index: int) {
	if index < 0 || index >= lobby.count { return }
	slot := &lobby.slots[index]
	switch slot.kind {
	case .Human:
		slot.kind = .Computer
	case .Computer:
		for i in 0 ..< lobby.count {
			if i != index && lobby.slots[i].kind == .Human { lobby.slots[i].kind = .Computer }
		}
		slot.kind = .Human
	}
}

// lobby_set_all_computer makes every slot a computer: a spectator game.
lobby_set_all_computer :: proc(lobby: ^Lobby) {
	for i in 0 ..< lobby.count {
		if lobby.slots[i].kind == .Human { lobby_cycle(lobby, i) }
	}
}

// lobby_human is the index of the Human slot, or -1.
lobby_human :: proc(lobby: ^Lobby) -> int {
	for i in 0 ..< lobby.count {
		if lobby.slots[i].kind == .Human { return i }
	}
	return -1
}

// lobby_humans counts the Human slots; the lobby keeps it at most one.
lobby_humans :: proc(lobby: ^Lobby) -> (count: int) {
	for i in 0 ..< lobby.count {
		if lobby.slots[i].kind == .Human { count += 1 }
	}
	return
}

// lobby_setup is what Start gives the mission.
lobby_setup :: proc(lobby: ^Lobby) -> Lobby_Setup {
	setup := Lobby_Setup{local_player = NO_LOCAL_PLAYER, spectator = true}
	for i in 0 ..< lobby.count {
		slot := lobby.slots[i]
		switch slot.kind {
		case .Human:
			setup.local_player = slot.player
			setup.spectator = false
		case .Computer:
			if slot.player >= 0 && slot.player < MAX_JOB_PLAYERS { setup.computer[slot.player] = true }
		}
	}
	return setup
}

// lobby_colour_palette names the GUI palette set that colours a slot's dot.
// gui.cif declares ten `Player Color <name>` sets in this order; the engine's
// colour indices agree at 0 (blue), 6 (white) and 9 (black)
// (CRITTER_COLOUR_PREFERENCE), so the order is read as the index [I].
LOBBY_COLOUR_PALETTES :: [PERSON_PLAYER_COLOURS]string{
	"Player Color Blue", "Player Color Red", "Player Color Yellow", "Player Color Cyan", "Player Color Green",
	"Player Color Violet", "Player Color White", "Player Color Orange", "Player Color Brown", "Player Color Black",
}

lobby_colour_palette :: proc(colour: int) -> string {
	palettes := LOBBY_COLOUR_PALETTES
	return palettes[person_colour_index(colour)]
}
