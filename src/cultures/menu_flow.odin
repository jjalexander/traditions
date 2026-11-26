package cultures

// The focused menu flow connects the three in-scope screens through the action
// ids their controls declare (GUI_BUTTON/GUI_BITMAPBUTTON argument 9). Nothing
// here guesses a control: an id that is not in the table does nothing, and an id
// that belongs to a screen outside this build is reported as ignored.

MENU_MAIN_SCREEN :: "Main Screen"
MENU_SINGLEPLAYER_SCREEN :: "Singleplayer Screen"
MENU_TUTORIAL_SCREEN :: "Single Tutorial Screen"
MENU_BEGINNER_SCREEN :: "Select Easy Map Screen"
MENU_NEW_SCENARIO_SCREEN :: "Select Map Screen"
// The player selection screen a double-click on a beginner scenario or a free
// game opens (lobby.odin, viewer_lobby.odin): the original's multiplayer lobby.
MENU_LOBBY_SCREEN :: "MP Lobby"

// Declared action ids, as seen in gui.cif for the three screens.
MENU_ID_MAIN_SINGLE :: 101
MENU_ID_MAIN_MULTI :: 102
MENU_ID_MAIN_OPTIONS :: 103
MENU_ID_MAIN_REPLAY :: 104
MENU_ID_MAIN_CREDITS :: 105
MENU_ID_BACK :: 106
MENU_ID_MAIN_EXIT :: 107
MENU_ID_SINGLE_TUTORIAL :: 108
MENU_ID_SINGLE_NEW_SCENARIO :: 109
MENU_ID_SINGLE_NEW_CAMPAIGN :: 110
MENU_ID_SINGLE_EASY_MAPS :: 111
MENU_ID_SINGLE_CONTINUE :: 112
MENU_ID_SINGLE_LOAD :: 113
// The MP Lobby's "Start Game" bitmap button (the crossed swords).
MENU_ID_LOBBY_START :: 146

MENU_HISTORY_DEPTH :: 4

Menu_Action :: enum {
	None,
	Go_Singleplayer,
	Go_Tutorial,
	Go_Beginner,
	Go_New_Scenario,
	Go_Main,
	Back,
	Quit,
	Ignored,
	Start_Game,
}

Menu_Step :: enum {
	None,
	Moved,
	Ignored,
	Quit,
	// The lobby's Start: the viewer starts the mission with the lobby's setup.
	Start_Game,
}

// Menu_Flow is the navigation state of the focused menu mode: the current screen
// and the bounded stack of screens the user came from.
Menu_Flow :: struct {
	history: [MENU_HISTORY_DEPTH]string,
	depth:   int,
	current: string,
}

menu_flow_reset :: proc(flow: ^Menu_Flow, screen: string) {
	flow^ = Menu_Flow{current = screen}
}

menu_flow_push :: proc(flow: ^Menu_Flow, screen: string) {
	if flow.depth >= MENU_HISTORY_DEPTH {
		for index in 1 ..< MENU_HISTORY_DEPTH {
			flow.history[index - 1] = flow.history[index]
		}
		flow.depth = MENU_HISTORY_DEPTH - 1
	}
	flow.history[flow.depth] = screen
	flow.depth += 1
}

// menu_action_for resolves the declared action id of a control on a screen. Ids
// that belong to screens outside this build report Ignored so the viewer can say
// so instead of pretending the click did something.
menu_screen_is :: proc(screen, wanted: string) -> bool {
	return gui_name_key(screen) == gui_name_key(wanted)
}

menu_action_for :: proc(screen: string, control_id: int) -> Menu_Action {
	switch {
	case menu_screen_is(screen, MENU_MAIN_SCREEN):
		switch control_id {
		case MENU_ID_MAIN_SINGLE:
			return .Go_Singleplayer
		case MENU_ID_MAIN_EXIT:
			return .Quit
		case MENU_ID_MAIN_MULTI, MENU_ID_MAIN_OPTIONS, MENU_ID_MAIN_REPLAY, MENU_ID_MAIN_CREDITS:
			return .Ignored
		}
	case menu_screen_is(screen, MENU_SINGLEPLAYER_SCREEN):
		switch control_id {
		case MENU_ID_SINGLE_TUTORIAL:
			return .Go_Tutorial
		case MENU_ID_SINGLE_EASY_MAPS:
			return .Go_Beginner
		case MENU_ID_SINGLE_NEW_SCENARIO:
			return .Go_New_Scenario
		case MENU_ID_BACK:
			return .Back
		case MENU_ID_MAIN_SINGLE, MENU_ID_MAIN_MULTI, MENU_ID_MAIN_OPTIONS, MENU_ID_MAIN_REPLAY, MENU_ID_MAIN_CREDITS,
		     MENU_ID_SINGLE_NEW_CAMPAIGN,
		     MENU_ID_SINGLE_CONTINUE, MENU_ID_SINGLE_LOAD:
			return .Ignored
		}
	case menu_screen_is(screen, MENU_NEW_SCENARIO_SCREEN):
		switch control_id {
		case MENU_ID_BACK:
			return .Back
		case MENU_ID_MAIN_SINGLE, MENU_ID_MAIN_MULTI, MENU_ID_MAIN_OPTIONS, MENU_ID_MAIN_REPLAY, MENU_ID_MAIN_CREDITS:
			return .Ignored
		}
	case menu_screen_is(screen, MENU_BEGINNER_SCREEN):
		switch control_id {
		case MENU_ID_BACK:
			return .Back
		case MENU_ID_MAIN_SINGLE, MENU_ID_MAIN_MULTI, MENU_ID_MAIN_OPTIONS, MENU_ID_MAIN_REPLAY, MENU_ID_MAIN_CREDITS:
			return .Ignored
		}
	case menu_screen_is(screen, MENU_TUTORIAL_SCREEN):
		switch control_id {
		case MENU_ID_BACK:
			return .Back
		case MENU_ID_MAIN_SINGLE, MENU_ID_MAIN_MULTI, MENU_ID_MAIN_OPTIONS, MENU_ID_MAIN_REPLAY, MENU_ID_MAIN_CREDITS:
			return .Ignored
		}
	case menu_screen_is(screen, MENU_LOBBY_SCREEN):
		switch control_id {
		case MENU_ID_LOBBY_START:
			return .Start_Game
		case MENU_ID_BACK:
			return .Back
		case MENU_ID_MAIN_SINGLE, MENU_ID_MAIN_MULTI, MENU_ID_MAIN_OPTIONS, MENU_ID_MAIN_REPLAY, MENU_ID_MAIN_CREDITS:
			return .Ignored
		}
	}
	return .None
}

// menu_flow_open_lobby moves from a map list to the lobby; Back returns to the
// list.
menu_flow_open_lobby :: proc(flow: ^Menu_Flow) {
	if menu_screen_is(flow.current, MENU_LOBBY_SCREEN) { return }
	menu_flow_push(flow, flow.current)
	flow.current = MENU_LOBBY_SCREEN
}

// menu_flow_apply performs one action and returns the resulting screen. Moved
// reports a screen change; Ignored leaves the screen alone.
menu_flow_apply :: proc(flow: ^Menu_Flow, action: Menu_Action) -> (Menu_Step, string) {
	switch action {
	case .Go_Singleplayer:
		menu_flow_push(flow, flow.current)
		flow.current = MENU_SINGLEPLAYER_SCREEN
		return .Moved, flow.current
	case .Go_Tutorial:
		menu_flow_push(flow, flow.current)
		flow.current = MENU_TUTORIAL_SCREEN
		return .Moved, flow.current
	case .Go_Beginner:
		menu_flow_push(flow, flow.current)
		flow.current = MENU_BEGINNER_SCREEN
		return .Moved, flow.current
	case .Go_New_Scenario:
		menu_flow_push(flow, flow.current)
		flow.current = MENU_NEW_SCENARIO_SCREEN
		return .Moved, flow.current
	case .Go_Main:
		menu_flow_push(flow, flow.current)
		flow.current = MENU_MAIN_SCREEN
		return .Moved, flow.current
	case .Back:
		if flow.depth > 0 {
			flow.depth -= 1
			flow.current = flow.history[flow.depth]
			return .Moved, flow.current
		}
		return .None, flow.current
	case .Quit:
		return .Quit, flow.current
	case .Start_Game:
		return .Start_Game, flow.current
	case .Ignored:
		return .Ignored, flow.current
	case .None:
	}
	return .None, flow.current
}

// gui_control_action_id reads the declared action id of a clickable control.
gui_control_action_id :: proc(field: ^Definition_Field) -> (int, bool) {
	switch field.key {
	case "GUI_BUTTON", "GUI_BITMAPBUTTON", "GUI_BITMAPBUTTON_O":
	case:
		return 0, false
	}
	if len(field.args) < 10 { return 0, false }
	return definition_integer(field.args[9])
}
