package cultures

// The game-state API (--api PORT): a read-only HTTP endpoint on 127.0.0.1 that
// answers JSON about the running mission. It is polled on the main thread
// (once a frame in the viewer, once a game second in autoplay), so a request
// reads the world between steps and needs no locking; nothing on the request
// path changes the simulation. docs/API.md lists the endpoints.

import "core:fmt"
import "core:net"
import "core:strconv"
import "core:strings"
import "core:time"

// A request not complete within this long is dropped.
GAME_API_DEADLINE :: 2 * time.Second
GAME_API_MAX_REQUEST :: 4096
// Connections accepted per poll; the rest wait for the next one.
GAME_API_ACCEPTS :: 8

Game_Api_Client :: struct {
	socket: net.TCP_Socket,
	since:  time.Tick,
	got:    int,
	buf:    [GAME_API_MAX_REQUEST]u8,
}

Game_Api :: struct {
	active:   bool,
	port:     int,
	listener: net.TCP_Socket,
	clients:  [dynamic]Game_Api_Client,
	// The API's own view, built only when a request asks for a player.
	view:     Player_View,
}

// game_api_start listens on 127.0.0.1:port; false (and a message) when the
// port cannot be had.
game_api_start :: proc(api: ^Game_Api, port: int) -> bool {
	listener, err := net.listen_tcp(net.Endpoint{address = net.IP4_Loopback, port = port})
	if err != nil {
		fmt.eprintfln("API: cannot listen on 127.0.0.1:%d: %v", port, err)
		return false
	}
	if net.set_blocking(listener, false) != nil {
		fmt.eprintfln("API: cannot make the listener non-blocking")
		net.close(listener)
		return false
	}
	api.listener, api.port, api.active = listener, port, true
	fmt.printfln("API listening on http://127.0.0.1:%d/", port)
	return true
}

game_api_stop :: proc(api: ^Game_Api) {
	for &c in api.clients { net.close(c.socket) }
	delete(api.clients)
	destroy_player_view(&api.view)
	if api.active { net.close(api.listener) }
	api^ = {}
}

// game_api_poll accepts waiting connections and answers every complete
// request. It never blocks on a client that has not sent its request yet:
// such a connection is kept to the next poll, up to GAME_API_DEADLINE.
game_api_poll :: proc(api: ^Game_Api, viewer: ^Viewer, computers: []Computer_Player) {
	if !api.active { return }
	for _ in 0 ..< GAME_API_ACCEPTS {
		client, _, err := net.accept_tcp(api.listener)
		if err != .None { break }
		// Winsock hands the listener's non-blocking mode to the accepted socket;
		// set it either way.
		net.set_blocking(client, false)
		append(&api.clients, Game_Api_Client{socket = client, since = time.tick_now()})
	}
	for i := len(api.clients) - 1; i >= 0; i -= 1 {
		c := &api.clients[i]
		done := false
		for c.got < len(c.buf) {
			n, err := net.recv_tcp(c.socket, c.buf[c.got:])
			if err == .Would_Block { break }
			if err != .None || n == 0 { done = true; break }
			c.got += n
		}
		request := string(c.buf[:c.got])
		if strings.contains(request, "\r\n\r\n") || strings.contains(request, "\n\n") || c.got == len(c.buf) {
			game_api_answer(api, c.socket, request, viewer, computers)
			done = true
		} else if time.tick_since(c.since) > GAME_API_DEADLINE {
			done = true
		}
		if done {
			net.close(c.socket)
			unordered_remove(&api.clients, i)
		}
	}
}

@(private = "file")
game_api_answer :: proc(api: ^Game_Api, socket: net.TCP_Socket, request: string, viewer: ^Viewer, computers: []Computer_Player) {
	line := request
	if end := strings.index_any(line, "\r\n"); end >= 0 { line = line[:end] }
	parts := strings.fields(line, context.temp_allocator)
	method, path := "", ""
	if len(parts) >= 2 { method, path = parts[0], parts[1] }
	status, body := game_api_handle(viewer, computers, &api.view, method, path)
	reason := "OK"
	switch status {
	case 400: reason = "Bad Request"
	case 404: reason = "Not Found"
	case 405: reason = "Method Not Allowed"
	case 503: reason = "Service Unavailable"
	}
	response := fmt.tprintf("HTTP/1.1 %d %s\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\nAccess-Control-Allow-Origin: *\r\n\r\n%s", status, reason, len(body), body)
	// The answer is small and the client is on this machine: send it whole,
	// blocking, before the frame's temp memory goes.
	net.set_blocking(socket, true)
	data := transmute([]u8)response
	for len(data) > 0 {
		n, err := net.send_tcp(socket, data)
		if err != .None || n <= 0 { break }
		data = data[n:]
	}
}

// game_api_handle answers one request: the HTTP status and the JSON body (temp
// memory). It only reads the world.
game_api_handle :: proc(viewer: ^Viewer, computers: []Computer_Player, view: ^Player_View, method, path: string) -> (status: int, body: string) {
	if method != "GET" { return 405, `{"error":"only GET is supported"}` }
	path := path
	if q := strings.index_byte(path, '?'); q >= 0 { path = path[:q] }
	path = strings.trim_right(path, "/")
	if path == "" {
		return 200, `{"endpoints":["/state","/player/N","/player/N/settlers"],"doc":"docs/API.md"}`
	}
	jobs := &viewer.jobs
	if !jobs.active { return 503, `{"error":"no game running"}` }
	if path == "/state" { return 200, game_api_state(viewer, computers, view) }
	if strings.has_prefix(path, "/player/") {
		rest := path[len("/player/"):]
		number, tail := rest, ""
		if slash := strings.index_byte(rest, '/'); slash >= 0 { number, tail = rest[:slash], rest[slash:] }
		p, parsed := strconv.parse_int(number, 10)
		if !parsed || p < 0 || p >= MAX_JOB_PLAYERS { return 400, `{"error":"player must be 0..5"}` }
		switch tail {
		case "": return 200, game_api_player(viewer, computers, view, p)
		case "/settlers": return 200, game_api_settlers(viewer, view, p)
		}
	}
	return 404, `{"error":"unknown endpoint; see /"}`
}

@(private = "file")
game_api_build_view :: proc(viewer: ^Viewer, view: ^Player_View, p: int) {
	jobs := &viewer.jobs
	economy := jobs.economy.active ? &jobs.economy.economy : nil
	combat_state := jobs.combat.active ? &jobs.combat.state : nil
	combat_rules := jobs.combat.active ? &jobs.combat.config.rules : nil
	player_view_build(view, p, &jobs.session, economy, &viewer.map_view.house_set, combat_state, combat_rules)
}

// game_api_present: the players with a living settler or a standing house
// (also the rows of the military HUD, viewer_military.odin).
game_api_present :: proc(session: ^Job_Session) -> (present: [MAX_JOB_PLAYERS]bool) {
	for &s in session.settlers {
		if !s.dead && s.player >= 0 && s.player < MAX_JOB_PLAYERS { present[s.player] = true }
	}
	for &w in session.workplaces {
		if !w.destroyed && w.player >= 0 && w.player < MAX_JOB_PLAYERS { present[w.player] = true }
	}
	return
}

@(private = "file")
game_api_string :: proc(b: ^strings.Builder, s: string) {
	strings.write_byte(b, '"')
	for r in s {
		switch r {
		case '"': strings.write_string(b, `\"`)
		case '\\': strings.write_string(b, `\\`)
		case '\n': strings.write_string(b, `\n`)
		case '\r': strings.write_string(b, `\r`)
		case '\t': strings.write_string(b, `\t`)
		case:
			if r < 0x20 { fmt.sbprintf(b, `\u%04x`, int(r)) } else { strings.write_rune(b, r) }
		}
	}
	strings.write_byte(b, '"')
}

@(private = "file")
game_api_computer :: proc(computers: []Computer_Player, p: int) -> string {
	if p < len(computers) && computers[p].think != nil { return computers[p].name }
	return ""
}

@(private = "file")
game_api_state :: proc(viewer: ^Viewer, computers: []Computer_Player, view: ^Player_View) -> string {
	jobs := &viewer.jobs
	b := strings.builder_make(context.temp_allocator)
	seconds := jobs.economy.active ? jobs.economy.economy.seconds : 0
	fmt.sbprintf(&b, `{{"seconds":%.1f,"clock":"%d:%02d","running":%v,"paused":%v`, seconds, int(seconds) / 60, int(seconds) % 60, viewer.sim_running, viewer.paused)
	if jobs.combat.active {
		state, rules := &jobs.combat.state, &jobs.combat.config.rules
		fmt.sbprintf(&b, `,"truce":{{"active":%v,"rule":"%s","peace_minutes":%d,"peace_soldiers":%d,"most_soldiers":%d,"leader":%d,"over":%v,"ended_at":%.1f}}`,
			combat_peace(state, rules), rules.peace_soldiers > 0 ? "soldiers" : "minutes", rules.peace_minutes, rules.peace_soldiers,
			state.peace_most, state.peace_over || rules.peace_soldiers > 0 ? state.peace_leader : -1, state.peace_over, state.peace_ended_at)
	} else {
		strings.write_string(&b, `,"truce":null`)
	}
	// The game decided (victory.odin): its winners and when.
	v := &viewer.victory
	fmt.sbprintf(&b, `,"over":%v,"winners":[`, v.over)
	first_winner := true
	for won, p in v.winners {
		if !won { continue }
		if !first_winner { strings.write_byte(&b, ',') }
		first_winner = false
		fmt.sbprintf(&b, "%d", p)
	}
	fmt.sbprintf(&b, `],"won_at":%.1f`, v.over ? v.seconds : 0)
	strings.write_string(&b, `,"players":[`)
	present := game_api_present(&jobs.session)
	first := true
	for p in 0 ..< MAX_JOB_PLAYERS {
		if !present[p] { continue }
		game_api_build_view(viewer, view, p)
		if !first { strings.write_byte(&b, ',') }
		first = false
		men, women, children, soldiers, top, idle := 0, 0, 0, 0, 0, 0
		by_job := make(map[int]int, context.temp_allocator)
		for &s in view.settlers {
			switch {
			case !s.adult: children += 1
			case s.class == .Soldier:
				soldiers += 1
				by_job[s.job] += 1
				if ai_soldier_rank(s.job) == 3 { top += 1 }
			case s.female: women += 1
			case: men += 1
			}
			if ai_free(&s) { idle += 1 }
		}
		fmt.sbprintf(&b, `{{"player":%d,"tribe":"%s","computer":`, p, script_tribe_name(view.tribe))
		game_api_string(&b, game_api_computer(computers, p))
		fmt.sbprintf(&b, `,"eliminated":%v,"alive":%d,"men":%d,"women":%d,"children":%d,"soldiers":%d,"soldiers_top_rank":%d,"soldiers_by_job":{{`,
			view.eliminated, len(view.settlers), men, women, children, soldiers, top)
		jfirst := true
		for job in 0 ..= MAX_JOB_NUMBER {
			n, has := by_job[job]
			if !has { continue }
			if !jfirst { strings.write_byte(&b, ',') }
			jfirst = false
			fmt.sbprintf(&b, `"%d":%d`, job, n)
		}
		fmt.sbprintf(&b, `}},"idle":%d,"food":%d,"houses":%d,"sites":%d,"attitude":[`, idle, view.goods[GOOD_FOOD], len(view.houses), len(view.sites))
		for a, i in view.attitude {
			if i > 0 { strings.write_byte(&b, ',') }
			fmt.sbprintf(&b, "%d", a)
		}
		strings.write_string(&b, `],"hostile_to":[`)
		for h, i in view.hostile_to {
			if i > 0 { strings.write_byte(&b, ',') }
			fmt.sbprintf(&b, "%v", h)
		}
		strings.write_string(&b, "]}")
	}
	strings.write_string(&b, "]}")
	return strings.to_string(b)
}

@(private = "file")
game_api_player :: proc(viewer: ^Viewer, computers: []Computer_Player, view: ^Player_View, p: int) -> string {
	game_api_build_view(viewer, view, p)
	b := strings.builder_make(context.temp_allocator)
	fmt.sbprintf(&b, `{{"player":%d,"tribe":"%s","computer":`, p, script_tribe_name(view.tribe))
	game_api_string(&b, game_api_computer(computers, p))
	strings.write_string(&b, `,"goods":{`)
	gfirst := true
	for n, good in view.goods {
		if n == 0 { continue }
		if !gfirst { strings.write_byte(&b, ',') }
		gfirst = false
		fmt.sbprintf(&b, `"%s":%d`, SCRIPT_GOOD_NAMES[good], n)
	}
	strings.write_string(&b, `},"houses":[`)
	for &h, i in view.houses {
		if i > 0 { strings.write_byte(&b, ',') }
		fmt.sbprintf(&b, `{{"workplace":%d,"name":`, h.workplace)
		game_api_string(&b, h.name)
		fmt.sbprintf(&b, `,"kind":"%v","x":%d,"y":%d,"workers":%d,"places":%d,"stock":{{`, h.kind, h.x, h.y, h.workers, h.places)
		sfirst := true
		for good in 0 ..< GOOD_TYPES {
			n := stock_units(&h.stock, good)
			if n == 0 { continue }
			if !sfirst { strings.write_byte(&b, ',') }
			sfirst = false
			fmt.sbprintf(&b, `"%s":%d`, SCRIPT_GOOD_NAMES[good], n)
		}
		strings.write_string(&b, "}}")
	}
	strings.write_string(&b, `],"sites":[`)
	for &s, i in view.sites {
		if i > 0 { strings.write_byte(&b, ',') }
		fmt.sbprintf(&b, `{{"workplace":%d,"name":`, s.workplace)
		game_api_string(&b, s.name)
		fmt.sbprintf(&b, `,"x":%d,"y":%d,"steps":%d,"build_time":%d}}`, s.x, s.y, s.steps, s.build_time)
	}
	strings.write_byte(&b, ']')
	if p < len(computers) && computers[p].name == "script" && computers[p].memory != nil {
		a := (^Script_Ai)(computers[p].memory)
		fmt.sbprintf(&b, `,"script":{{"births":%d,"recruits":%d,"drafted":%d,"kitted":%d,"promoted":%d,"stationed":%d,"armies":%d,"wars":%d,"attacks":%d,"retreats":%d,"stormed":%d,"disbanded":%d,"called_off":%d,"food_short":%d,"none_kept":%d,"repaired":%d,"war_active":%v,"war_preparing":%v,"war_target":%d,"army":%d,"kit":{{"target":"%s","step":"%v","house":"%s","good":%d,"picks":%d,"stalls":%d}}}}`,
			a.births, a.recruits, a.drafted, a.kitted, a.promoted, a.stationed, a.armies, a.wars, a.attacks, a.retreats, a.stormed,
			a.disbanded, a.called_off, a.food_short, a.none_kept, a.repaired,
			a.war.active, a.war.active && a.war.preparing, a.war.active ? a.war.target : -1, a.war.active ? len(a.war.soldiers) : 0,
			a.kit.chosen ? fmt.tprint(a.kit.target) : "", a.kit.step, a.kit.house, a.kit.good, a.kit.picks, a.kit.stalls)
	}
	strings.write_byte(&b, '}')
	return strings.to_string(b)
}

@(private = "file")
game_api_settlers :: proc(viewer: ^Viewer, view: ^Player_View, p: int) -> string {
	game_api_build_view(viewer, view, p)
	book := &viewer.jobs.session.book
	b := strings.builder_make(context.temp_allocator)
	fmt.sbprintf(&b, `{{"player":%d,"settlers":[`, p)
	for &s, i in view.settlers {
		if i > 0 { strings.write_byte(&b, ',') }
		name := ""
		if job_type, known := job_type_for(book, s.job); known { name = job_type.name }
		fmt.sbprintf(&b, `{{"settler":%d,"job":%d,"job_name":`, s.settler, s.job)
		game_api_string(&b, name)
		fmt.sbprintf(&b, `,"class":"%v","adult":%v,"female":%v,"x":%d,"y":%d,"inside":%v,"in_house":%d,"workplace":%d,"errand":"%v","food":%d,"sleep":%d,"life":%d,"fighting":%v}}`,
			s.class, s.adult, s.female, s.x, s.y, s.inside, s.in_house, s.workplace, s.errand, s.needs[.Food], s.needs[.Sleep], s.life, s.fighting)
	}
	strings.write_string(&b, "]}")
	return strings.to_string(b)
}
