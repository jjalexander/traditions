package cultures

import "core:encoding/json"
import "core:strings"
import "core:testing"

// The game-state API's handler on the job-session fixture, without sockets:
// the index and the refusals answer without a game, the state and player
// endpoints answer valid JSON about the session once one runs.
@(test)
game_api_answers_the_state_of_the_running_game :: proc(t: ^testing.T) {
	viewer := new(Viewer)
	defer free(viewer)
	view: Player_View
	defer destroy_player_view(&view)
	computers: [MAX_JOB_PLAYERS]Computer_Player

	status, body := game_api_handle(viewer, computers[:], &view, "GET", "/")
	testing.expect_value(t, status, 200)
	testing.expect(t, strings.contains(body, "/state"))
	status, _ = game_api_handle(viewer, computers[:], &view, "GET", "/state")
	testing.expect_value(t, status, 503)
	status, _ = game_api_handle(viewer, computers[:], &view, "POST", "/state")
	testing.expect_value(t, status, 405)

	jobs, error := build_rules_fixture()
	defer destroy_job_fixture(&jobs)
	testing.expect_value(t, error, Definition_Error.None)
	lines := job_session_mission_lines()
	data := make_cif_text_fixture(lines[:])
	defer delete(data)
	mission, _ := parse_mission(data[:])
	defer destroy_mission(&mission)
	testing.expect_value(t, begin_job_session(&viewer.jobs.session, &mission, &jobs.creatures, &jobs.houses, jobs.level_data[:], jobs.tribe_data[:]), Definition_Error.None)
	defer destroy_job_session(&viewer.jobs.session)
	viewer.jobs.active = true

	alive := [MAX_JOB_PLAYERS]int{}
	for &s in viewer.jobs.session.settlers {
		if !s.dead && s.player >= 0 && s.player < MAX_JOB_PLAYERS { alive[s.player] += 1 }
	}
	status, body = game_api_handle(viewer, computers[:], &view, "GET", "/state?x=1")
	testing.expect_value(t, status, 200)
	parsed, err := json.parse_string(body, allocator = context.temp_allocator)
	testing.expectf(t, err == nil, "/state is not JSON: %v\n%s", err, body)
	if root, ok := parsed.(json.Object); ok {
		players := root["players"].(json.Array) or_else nil
		testing.expect(t, len(players) > 0)
		for p in players {
			o := p.(json.Object) or_else nil
			n := int(o["player"].(json.Float) or_else -1)
			testing.expect(t, n >= 0 && n < MAX_JOB_PLAYERS)
			if n >= 0 && n < MAX_JOB_PLAYERS { testing.expect_value(t, int(o["alive"].(json.Float) or_else -1), alive[n]) }
		}
		_, has_truce := root["truce"]
		testing.expect(t, has_truce)
	} else {
		testing.fail_now(t, "/state is not an object")
	}

	for path in ([]string{"/player/0", "/player/0/settlers", "/player/1/"}) {
		status, body = game_api_handle(viewer, computers[:], &view, "GET", path)
		testing.expectf(t, status == 200, "%s: %d", path, status)
		_, err = json.parse_string(body, allocator = context.temp_allocator)
		testing.expectf(t, err == nil, "%s is not JSON: %v\n%s", path, err, body)
	}
	status, body = game_api_handle(viewer, computers[:], &view, "GET", "/player/0/settlers")
	testing.expect(t, strings.count(body, `"settler":`) == alive[0])
	status, _ = game_api_handle(viewer, computers[:], &view, "GET", "/player/9")
	testing.expect_value(t, status, 400)
	status, _ = game_api_handle(viewer, computers[:], &view, "GET", "/nothing")
	testing.expect_value(t, status, 404)
}
