package cultures

import "core:testing"

@(private = "file")
lobby_test_mission :: proc(t: ^testing.T, lobby: ^Lobby) {
	lines := [?]Cif_Line{
		{kind = 1, text = "Control"},
		{kind = 2, text = "MapFile \"x.map\""},
		{kind = 1, text = "StartUp"},
		{kind = 2, text = "SetCreature 0 0 10 10 1"},
		{kind = 2, text = "SetCreature 2 0 20 10 1"},
		{kind = 2, text = "SetCreature 255 180 30 30 1"},
		{kind = 2, text = "SetHouse 3 \"woodworker_tent\" 40 42 1"},
		{kind = 2, text = "Tribe 2 3"},
		{kind = 2, text = "Tribe 3 2"},
		{kind = 2, text = "PlayerColor 3 7"},
		{kind = 2, text = "NameTribe 0 10"},
		{kind = 2, text = "NameChief 0 11"},
		{kind = 2, text = "NameTribe 2 20"},
		// Player 2's chief names no text; player 3 has no names.
		{kind = 2, text = "NameChief 2 99"},
		{kind = 1, text = "Mission"},
		// Outside StartUp: not read.
		{kind = 2, text = "Tribe 0 4"},
		{kind = 2, text = "NameTribe 3 20"},
	}
	data := make_cif_text_fixture(lines[:])
	defer delete(data)
	mission, error := parse_mission(data[:])
	defer destroy_mission(&mission)
	testing.expect_value(t, error, Mission_Error.None)
	// The map's text file: `sn` sets the id, each `s` after it takes the next.
	text_lines := [?]Cif_Line{
		{kind = 1, text = "text"},
		{kind = 2, text = "sn 0 \"X Valley\""},
		{kind = 2, text = "s \"A description.\""},
		{kind = 2, text = "sn 10 \"The Sorensens\""},
		{kind = 2, text = "s \"Ejorn Sorens\""},
		{kind = 2, text = "sn 20 \"Maza Chinta\""},
	}
	text_data := make_cif_text_fixture(text_lines[:])
	defer delete(text_data)
	definition, text_error := parse_definition(text_data[:])
	defer destroy_definition(&definition)
	testing.expect_value(t, text_error, Definition_Error.None)
	texts: Lobby_Texts
	defer delete(texts)
	lobby_read_texts(&definition, &texts)
	testing.expect_value(t, texts[1], "A description.")
	testing.expect_value(t, texts[11], "Ejorn Sorens")
	lobby_from_mission(lobby, &mission, "data_m/x.map", &texts)
}

@(test)
lobby_rows_come_from_the_mission_players :: proc(t: ^testing.T) {
	lobby: Lobby
	defer destroy_lobby(&lobby)
	lobby_test_mission(t, &lobby)
	// Players 0, 2 and 3 have people or houses; the critter's 255 makes no slot.
	testing.expect_value(t, lobby.count, 3)
	testing.expect_value(t, lobby.map_path, "data_m/x.map")
	testing.expect_value(t, lobby.slots[0].player, 0)
	testing.expect_value(t, lobby.slots[1].player, 2)
	testing.expect_value(t, lobby.slots[2].player, 3)
	testing.expect_value(t, lobby.slots[0].tribe, 0)
	testing.expect_value(t, lobby.slots[1].tribe, 3)
	testing.expect_value(t, lobby.slots[2].tribe, 2)
	// A player without PlayerColor keeps his index as colour.
	testing.expect_value(t, lobby.slots[1].colour, 2)
	testing.expect_value(t, lobby.slots[2].colour, 7)
	testing.expect_value(t, lobby_colour_palette(lobby.slots[2].colour), "Player Color Orange")
	// Default: the first slot is the human, the rest computers.
	testing.expect_value(t, lobby.slots[0].kind, Lobby_Slot_Kind.Human)
	testing.expect_value(t, lobby.slots[1].kind, Lobby_Slot_Kind.Computer)
	testing.expect_value(t, lobby.slots[2].kind, Lobby_Slot_Kind.Computer)
	// Names from NameTribe / NameChief through the text file; a missing text
	// falls back to the tribe kind and "Player N".
	testing.expect_value(t, lobby.slots[0].tribe_name, "The Sorensens")
	testing.expect_value(t, lobby.slots[0].name, "Ejorn Sorens")
	testing.expect_value(t, lobby.slots[1].tribe_name, "Maza Chinta")
	testing.expect_value(t, lobby.slots[1].name, "Player 3")
	testing.expect_value(t, lobby.slots[2].tribe_name, tribe_display_name(2))
	testing.expect_value(t, lobby.slots[2].name, "Player 4")
}

@(test)
lobby_type_cycling_keeps_at_most_one_human :: proc(t: ^testing.T) {
	lobby: Lobby
	defer destroy_lobby(&lobby)
	lobby_test_mission(t, &lobby)
	// A computer made human takes the human's place.
	lobby_cycle(&lobby, 2)
	testing.expect_value(t, lobby_humans(&lobby), 1)
	testing.expect_value(t, lobby_human(&lobby), 2)
	testing.expect_value(t, lobby.slots[0].kind, Lobby_Slot_Kind.Computer)
	// The names are the mission's and do not change with the kind.
	testing.expect_value(t, lobby.slots[0].name, "Ejorn Sorens")
	// The human clicked again becomes a computer: nobody is human.
	lobby_cycle(&lobby, 2)
	testing.expect_value(t, lobby_humans(&lobby), 0)
	testing.expect_value(t, lobby_human(&lobby), -1)
	// And back.
	lobby_cycle(&lobby, 1)
	testing.expect_value(t, lobby_humans(&lobby), 1)
	testing.expect_value(t, lobby_human(&lobby), 1)
	// Out-of-range clicks change nothing.
	lobby_cycle(&lobby, -1)
	lobby_cycle(&lobby, 3)
	testing.expect_value(t, lobby_human(&lobby), 1)
	// Every order of clicks keeps at most one human.
	for click in 0 ..< 12 {
		lobby_cycle(&lobby, (click * 7) % 3)
		testing.expect(t, lobby_humans(&lobby) <= 1)
	}
	lobby_set_all_computer(&lobby)
	testing.expect_value(t, lobby_humans(&lobby), 0)
}

@(test)
lobby_setup_gives_the_local_player_and_the_computer_slots :: proc(t: ^testing.T) {
	lobby: Lobby
	defer destroy_lobby(&lobby)
	lobby_test_mission(t, &lobby)
	setup := lobby_setup(&lobby)
	testing.expect_value(t, setup.local_player, 0)
	testing.expect(t, !setup.spectator)
	testing.expect(t, !setup.computer[0])
	testing.expect(t, setup.computer[2])
	testing.expect(t, setup.computer[3])
	testing.expect(t, !setup.computer[1])

	// The human in slot 3: local player 3, the others computers.
	lobby_cycle(&lobby, 2)
	setup = lobby_setup(&lobby)
	testing.expect_value(t, setup.local_player, 3)
	testing.expect(t, !setup.spectator)
	testing.expect(t, setup.computer[0] && setup.computer[2] && !setup.computer[3])

	// Every slot Computer: a spectator game with no local player.
	lobby_set_all_computer(&lobby)
	setup = lobby_setup(&lobby)
	testing.expect(t, setup.spectator)
	testing.expect_value(t, setup.local_player, NO_LOCAL_PLAYER)
	testing.expect(t, setup.computer[0] && setup.computer[2] && setup.computer[3])
	testing.expect(t, !setup.computer[1])
}

@(test)
lobby_screen_routes_start_and_back :: proc(t: ^testing.T) {
	testing.expect_value(t, menu_action_for(MENU_LOBBY_SCREEN, MENU_ID_LOBBY_START), Menu_Action.Start_Game)
	testing.expect_value(t, menu_action_for(MENU_LOBBY_SCREEN, MENU_ID_BACK), Menu_Action.Back)
	testing.expect_value(t, menu_action_for(MENU_LOBBY_SCREEN, MENU_ID_MAIN_MULTI), Menu_Action.Ignored)
	flow: Menu_Flow
	menu_flow_reset(&flow, MENU_BEGINNER_SCREEN)
	menu_flow_open_lobby(&flow)
	testing.expect_value(t, flow.current, MENU_LOBBY_SCREEN)
	step, screen := menu_flow_apply(&flow, .Start_Game)
	testing.expect_value(t, step, Menu_Step.Start_Game)
	testing.expect_value(t, screen, MENU_LOBBY_SCREEN)
	step, screen = menu_flow_apply(&flow, .Back)
	testing.expect_value(t, step, Menu_Step.Moved)
	testing.expect_value(t, screen, MENU_BEGINNER_SCREEN)
}
