package cultures

import "core:testing"

@(test)
menu_actions_come_from_the_declared_control_ids :: proc(t: ^testing.T) {
	testing.expect_value(t, menu_action_for(MENU_MAIN_SCREEN, 101), Menu_Action.Go_Singleplayer)
	testing.expect_value(t, menu_action_for(MENU_MAIN_SCREEN, 102), Menu_Action.Ignored)
	// The Exit control ends the session instead of being ignored.
	testing.expect_value(t, menu_action_for(MENU_MAIN_SCREEN, 107), Menu_Action.Quit)
	testing.expect_value(t, menu_action_for(MENU_MAIN_SCREEN, 999), Menu_Action.None)

	testing.expect_value(t, menu_action_for(MENU_SINGLEPLAYER_SCREEN, 108), Menu_Action.Go_Tutorial)
	testing.expect_value(t, menu_action_for(MENU_SINGLEPLAYER_SCREEN, 106), Menu_Action.Back)
	testing.expect_value(t, menu_action_for(MENU_SINGLEPLAYER_SCREEN, 111), Menu_Action.Go_Beginner)
	testing.expect_value(t, menu_action_for(MENU_SINGLEPLAYER_SCREEN, 112), Menu_Action.Ignored)
	testing.expect_value(t, menu_action_for(MENU_SINGLEPLAYER_SCREEN, 999), Menu_Action.None)

	testing.expect_value(t, menu_action_for(MENU_TUTORIAL_SCREEN, 106), Menu_Action.Back)
	testing.expect_value(t, menu_action_for(MENU_TUTORIAL_SCREEN, 101), Menu_Action.Ignored)
	testing.expect_value(t, menu_action_for(MENU_TUTORIAL_SCREEN, 999), Menu_Action.None)

	// Screen names match like every other GUI name: case and separators ignored.
	testing.expect_value(t, menu_action_for("single player screen", 108), Menu_Action.Go_Tutorial)
}

@(test)
menu_flow_walks_forward_and_back_with_a_bounded_history :: proc(t: ^testing.T) {
	flow: Menu_Flow
	menu_flow_reset(&flow, MENU_MAIN_SCREEN)

	step, screen := menu_flow_apply(&flow, .Go_Singleplayer)
	testing.expect_value(t, step, Menu_Step.Moved)
	testing.expect_value(t, screen, MENU_SINGLEPLAYER_SCREEN)

	step, screen = menu_flow_apply(&flow, .Go_Tutorial)
	testing.expect_value(t, step, Menu_Step.Moved)
	testing.expect_value(t, screen, MENU_TUTORIAL_SCREEN)
	testing.expect_value(t, flow.depth, 2)

	step, screen = menu_flow_apply(&flow, .Back)
	testing.expect_value(t, step, Menu_Step.Moved)
	testing.expect_value(t, screen, MENU_SINGLEPLAYER_SCREEN)

	step, screen = menu_flow_apply(&flow, .Back)
	testing.expect_value(t, step, Menu_Step.Moved)
	testing.expect_value(t, screen, MENU_MAIN_SCREEN)

	// Back on the first screen does nothing instead of wrapping around.
	step, screen = menu_flow_apply(&flow, .Back)
	testing.expect_value(t, step, Menu_Step.None)
	testing.expect_value(t, screen, MENU_MAIN_SCREEN)

	// Ignored ids never move.
	step, screen = menu_flow_apply(&flow, .Ignored)
	testing.expect_value(t, step, Menu_Step.Ignored)
	testing.expect_value(t, screen, MENU_MAIN_SCREEN)

	// The history is bounded; older entries fall out instead of growing forever.
	for _ in 0 ..< 10 {
		menu_flow_apply(&flow, .Go_Singleplayer)
		menu_flow_apply(&flow, .Back)
	}
	testing.expect(t, flow.depth <= MENU_HISTORY_DEPTH)
}
