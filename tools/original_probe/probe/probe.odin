// probe is a DLL for the original Cultures.exe (GOG, "Build 227", 2001-06-21) that logs the
// game's own clock, creature, animation, AI and house state on every world step, so timings
// can be measured on the original instead of read off the disassembly. Load it with
// tools/original_probe/inject.odin; see tools/original_probe/README.md.
//
// It is driven without keyboard focus and without the real cursor: commands are written to
// `probe.request` next to the DLL, and the game's cursor is a virtual one (GetCursorPos is
// redirected) with button messages posted to the game window.
package probe

import "base:runtime"
import "core:fmt"
import "core:strconv"
import win "core:sys/windows"

foreign import kernel32 "system:Kernel32.lib"
foreign import user32 "system:User32.lib"

@(default_calling_convention = "system")
foreign kernel32 {
	FlushInstructionCache :: proc(process: win.HANDLE, address: rawptr, size: uint) -> win.BOOL ---
	GetModuleHandleExW :: proc(flags: u32, name: rawptr, module: ^win.HMODULE) -> win.BOOL ---
}

@(default_calling_convention = "system")
foreign user32 {
	PostMessageA :: proc(hwnd: win.HWND, msg: u32, wparam: win.WPARAM, lparam: win.LPARAM) -> win.BOOL ---
	ClientToScreen :: proc(hwnd: win.HWND, point: ^win.POINT) -> win.BOOL ---
	SetWindowLongA :: proc(hwnd: win.HWND, index: i32, value: i32) -> i32 ---
	CallWindowProcA :: proc(previous: rawptr, hwnd: win.HWND, msg: u32, wparam: win.WPARAM, lparam: win.LPARAM) -> win.LRESULT ---
	ShowWindow :: proc(hwnd: win.HWND, command: i32) -> win.BOOL ---
}

// ---------------------------------------------------------------------------------------------
// Cultures.exe addresses (image base 0x400000, not relocated).

WORLD_PTR :: 0x4bcb58 // world: +0 next tick deadline (ms), +4 timer ticks, +8 world steps,
                      // +0xc world steps per 83 ms timer tick (the game speed, 0x41b3f8)
STEP_CALL :: 0x41b1ca // inside the step loop of 0x41b13b: call 0x41b518 (one world step)
STEP_CALL_BYTES :: [5]u8{0xe8, 0x49, 0x03, 0x00, 0x00}
STEP_FN :: 0x41b518   // thiscall (world), no stack arguments
FRAME_CALL :: 0x4524f2 // in-game loop: call 0x463381, the per-frame upload of the frame
FRAME_CALL_BYTES :: [5]u8{0xe8, 0x8a, 0x0e, 0x01, 0x00}
UPLOAD :: 0x463381    // thiscall (app; bitmap, x, y), callee pops 12

IAT_TIMEGETTIME :: 0x4a5338
IAT_PEEKMESSAGE :: 0x4a52d8 // called by the message pump 0x497dc0 in menus and in game
IAT_GETCURSORPOS :: 0x4a5308 // one call site, 0x497fdd: cursor minus window origin -> mouse
IAT_SETCURSORPOS :: 0x4a52d4 // 0x49806c: the game warps the real cursor
IAT_CLIPCURSOR :: 0x4a52fc   // 0x498089: and clips it
IAT_GETKEYSTATE :: 0x4a5298  // 0x49811c: mouse buttons polled every loop

CREATURES :: 0x4bcb38 // pool [[g]+0x1c]
FIGURES :: 0x4bcb50   // pool [[g]]: creature +0x16 indexes it
HOUSES :: 0x4bcb54    // pool [[g]]
HUMANS :: 0x4bcb4c    // pool [[g]]: creature +0x48 indexes it (person = elem+0x170, AI = +0x174)
ANIMS :: 0x4bcf78     // ^records of 0x104 bytes
CREATURE_TYPES :: 0x4bcf80 // ^records of 0x1d4 bytes
HOUSE_TYPES :: 0x4bcf84    // ^records of 0x6b8 bytes
LANDSCAPE_TYPES :: 0x4bcf8c // ^records of 0x6c bytes
MAP_W :: 0x4bcfdc
MAP_H :: 0x4bcfe0
MAP_MARKS :: 0x4bd034 // u16 per cell: 0xffff empty, 0x8000|n house n, else landscape type & 0x3ff
MOUSE :: 0x4cf000     // [[g]+0x10], +0x14 = cursor in frame pixels
SCREEN_STATE :: 0x4bd878 + 0x6c0 // 3 = in game
APP_DISPLAY :: 0x4bd8a8 // [[g]+0xc] = display; display+0x1c = back buffer surface

peek :: #force_inline proc "contextless" ($T: typeid, address: uintptr) -> T {
	return (^T)(address)^
}

poke :: #force_inline proc "contextless" ($T: typeid, address: uintptr, value: T) {
	(^T)(address)^ = value
}

// A pool object (0x424f65): +0x14 element size, +0x1c lowest used index, +0x1e highest used
// index, +0x24 element array. An element is in use when its first byte is not zero.
Pool :: struct {
	base:     uintptr,
	size:     uintptr,
	min, max: int,
}

read_pool :: proc "contextless" (object: uintptr) -> (p: Pool, ok: bool) {
	if object == 0 { return }
	p.base = peek(uintptr, object + 0x24)
	p.size = uintptr(peek(u32, object + 0x14))
	p.min = int(peek(u16, object + 0x1c))
	p.max = int(peek(u16, object + 0x1e))
	ok = p.base != 0 && p.size != 0
	return
}

pool_at :: #force_inline proc "contextless" (p: Pool, index: int) -> uintptr {
	return p.base + uintptr(index) * p.size
}

creature_pool :: proc "contextless" () -> (Pool, bool) {
	g := peek(uintptr, CREATURES)
	if g == 0 { return {}, false }
	return read_pool(peek(uintptr, g + 0x1c))
}

indirect_pool :: proc "contextless" (global: uintptr) -> (Pool, bool) {
	g := peek(uintptr, global)
	if g == 0 { return {}, false }
	return read_pool(peek(uintptr, g))
}

time_ms :: proc "contextless" () -> u32 {
	f := cast(proc "system" () -> u32)peek(rawptr, IAT_TIMEGETTIME)
	return f()
}

qpc_us :: proc "contextless" () -> i64 {
	@(static) frequency: win.LARGE_INTEGER
	if frequency == 0 { win.QueryPerformanceFrequency(&frequency) }
	now: win.LARGE_INTEGER
	win.QueryPerformanceCounter(&now)
	return i64(now) * 1_000_000 / i64(frequency)
}

// ---------------------------------------------------------------------------------------------
// Output files next to the DLL.

dll_dir: [520]u16
dll_dir_len := 0

output_path :: proc "contextless" (name: string) -> cstring16 {
	@(static) path: [600]u16
	n := copy(path[:], dll_dir[:dll_dir_len])
	for c in transmute([]u8)name {
		if n >= len(path) - 1 { break }
		path[n] = u16(c); n += 1
	}
	path[n] = 0
	return cstring16(raw_data(path[:]))
}

write_file :: proc(name: string, data: []u8, append: bool) {
	access := u32(win.FILE_APPEND_DATA) if append else win.GENERIC_WRITE
	disposition := u32(win.OPEN_ALWAYS) if append else win.CREATE_ALWAYS
	file := win.CreateFileW(output_path(name), access, win.FILE_SHARE_READ, nil, disposition, 0, nil)
	if file == win.INVALID_HANDLE_VALUE { return }
	written: win.DWORD
	win.WriteFile(file, raw_data(data), win.DWORD(len(data)), &written, nil)
	win.CloseHandle(file)
}

out_line :: proc(format: string, args: ..any) {
	buffer: [2048]u8
	s := fmt.bprintf(buffer[:], format, ..args)
	n := len(s)
	if n < len(buffer) { buffer[n] = '\n'; n += 1 }
	write_file("probe_out.txt", buffer[:n], true)
}

LOG_CAP :: 1 << 20

Log :: struct {
	file: win.HANDLE,
	n:    int,
	buf:  [LOG_CAP]u8,
}

L_TICKS :: 0
L_CREATURES :: 1
L_HOUSES :: 2
L_FRAMES :: 3
L_RAW :: 4
L_CELLS :: 5
L_MARKS :: 6
LOG_COUNT :: 7
LOG_SUFFIX := [LOG_COUNT]string{"_ticks.csv", "_creatures.csv", "_houses.csv", "_frames.csv", "_raw.txt", "_cells.csv", "_marks.csv"}
LOG_HEADER := [LOG_COUNT]string{
	"step,t_ms,qpc_us,timer_ticks,deadline_ms,speed,frame",
	"step,t_ms,idx,ctype,job,player,f0,f1,st2,pend,pend_a,pend_b,x,y,fflags,fdir,fspeed,fturn,fprog,ap_state,ap_anim,ap_sub,ap_frame,act_anim,act_plays,act_count,c40,c44,house,ai_mode,ai_arg,ai_done,ai_tx,ai_ty,k,cmd,sub,saved,cnt,carry,carry_n,land_at_target,food,sleep,life,conv,relig,freeze,failed,order,gear,beer,home,work,spouse,link,wants,birth,chars",
	"step,t_ms,idx,flags,type,s0,s1,s2,s3,s4,s5,s6,s7,anim64,idle6e,count70,crockery6a,furniture6b,oil6c,families4c",
	"frame,t_ms,qpc_us,step,speed,w0,anim0,sub0,frame0,prog0,x0,y0,w1,anim1,sub1,frame1,prog1,x1,y1,w2,anim2,sub2,frame2,prog2,x2,y2,w3,anim3,sub3,frame3,prog3,x3,y3",
	"# step idx creature=<hex> figure=<hex> person=<hex from elem+0x170>",
	"step,t_ms,x,y,old,new",
	"step,t_ms,text",
}

logs: [LOG_COUNT]Log
logging := false
log_name_buffer: [64]u8
log_name_len := 0

log_flush :: proc(l: ^Log) {
	if l.n == 0 { return }
	if l.file != nil && l.file != win.INVALID_HANDLE_VALUE {
		written: win.DWORD
		win.WriteFile(l.file, raw_data(l.buf[:l.n]), win.DWORD(l.n), &written, nil)
	}
	l.n = 0
}

log_room :: proc(l: ^Log, need: int) {
	if LOG_CAP - l.n < need { log_flush(l) }
}

log_printf :: proc(l: ^Log, format: string, args: ..any) {
	log_room(l, 4096)
	s := fmt.bprintf(l.buf[l.n:LOG_CAP - 1], format, ..args)
	l.n += len(s)
	l.buf[l.n] = '\n'
	l.n += 1
}

log_bytes :: proc(l: ^Log, s: string) {
	log_room(l, len(s) + 16)
	n := copy(l.buf[l.n:], transmute([]u8)s)
	l.n += n
}

log_hex :: proc(l: ^Log, address: uintptr, count: int) {
	digits := "0123456789abcdef"
	log_room(l, count * 2 + 16)
	for i in 0 ..< count {
		b := peek(u8, address + uintptr(i))
		l.buf[l.n] = digits[b >> 4]
		l.buf[l.n + 1] = digits[b & 15]
		l.n += 2
	}
}

logs_start :: proc(name: string) {
	logs_stop()
	log_name_len = copy(log_name_buffer[:], transmute([]u8)name)
	for i in 0 ..< LOG_COUNT {
		buffer: [128]u8
		file_name := fmt.bprintf(buffer[:], "%s%s", name, LOG_SUFFIX[i])
		logs[i].file = win.CreateFileW(output_path(file_name), win.GENERIC_WRITE, win.FILE_SHARE_READ, nil, win.CREATE_ALWAYS, 0, nil)
		logs[i].n = 0
		log_printf(&logs[i], "%s", LOG_HEADER[i])
	}
	logging = true
	house_snapshot_due = true
	cells_snapshot_due = true
}

logs_stop :: proc() {
	if !logging { return }
	for i in 0 ..< LOG_COUNT {
		log_flush(&logs[i])
		if logs[i].file != nil && logs[i].file != win.INVALID_HANDLE_VALUE { win.CloseHandle(logs[i].file) }
		logs[i].file = nil
	}
	logging = false
}

mark :: proc(format: string, args: ..any) {
	if !logging { return }
	buffer: [512]u8
	s := fmt.bprintf(buffer[:], format, ..args)
	world := peek(uintptr, WORLD_PTR)
	step := peek(u32, world + 8) if world != 0 else 0
	log_printf(&logs[L_MARKS], "%d,%d,%s", step, time_ms(), s)
}

// ---------------------------------------------------------------------------------------------
// Watch lists and state edits requested by the driver.

MAX_WATCH :: 64
watch_all := true
watch_player := 0
watch: [MAX_WATCH]int
watch_count := 0
frame_watch: [4]int
frame_watch_count := 0
raw_on := false

Keep :: struct { house, row, value: int }
keeps: [32]Keep
keep_count := 0

MAX_HOUSES :: 4096
House_Snap :: struct {
	flags:  u8,
	type:   u16,
	stock:  [8]u16,
	anim:   u32,
	idle:   u16,
	count:  u32,
	wear:   u32, // +0x68: +0x6a crockery, +0x6b furniture (+0x6c oil is in the next word)
	oil:    u8,  // +0x6c
	families: u8, // +0x4c
	active: bool,
}
house_cache: [MAX_HOUSES]House_Snap
house_snapshot_due := true

cells_on := false
cells_x0, cells_y0, cells_x1, cells_y1: int
cell_cache: [128 * 128]u16
cells_snapshot_due := true

frame_counter := 0

// The creature's figure (position and walking), person record and AI, or 0.
figure_of :: proc "contextless" (c: uintptr) -> uintptr {
	p, ok := indirect_pool(FIGURES)
	if !ok { return 0 }
	return pool_at(p, int(peek(u16, c + 0x16)))
}

is_human :: proc "contextless" (c: uintptr) -> bool {
	types := peek(uintptr, CREATURE_TYPES)
	if types == 0 { return false }
	return peek(u8, types + uintptr(peek(u16, c + 4)) * 0x1d4 + 0x18e) & 2 != 0
}

person_elem :: proc "contextless" (c: uintptr) -> uintptr {
	if !is_human(c) { return 0 }
	p, ok := indirect_pool(HUMANS)
	if !ok { return 0 }
	return pool_at(p, int(peek(u16, c + 0x48)))
}

marks_at :: proc "contextless" (x, y: int) -> int {
	w := int(peek(i32, MAP_W)); h := int(peek(i32, MAP_H))
	marks := peek(uintptr, MAP_MARKS)
	if marks == 0 || x < 0 || y < 0 || x >= w || y >= h { return -1 }
	return int(peek(u16, marks + uintptr(y * w + x) * 2))
}

creature_watched :: proc "contextless" (idx: int, c: uintptr) -> bool {
	if watch_all {
		return int(peek(u8, c + 3)) == watch_player && is_human(c)
	}
	for i in 0 ..< watch_count { if watch[i] == idx { return true } }
	return false
}

creature_row :: proc(step, t: u32, idx: int, c: uintptr) {
	fig := figure_of(c)
	fx, fy := -1, -1
	fflags, fdir, fspeed, fturn, fprog: u8
	if fig != 0 {
		fx = int(peek(u16, fig + 8)); fy = int(peek(u16, fig + 0xa))
		fflags = peek(u8, fig); fdir = peek(u8, fig + 0x1c); fspeed = peek(u8, fig + 0x1d)
		fturn = peek(u8, fig + 0x1e); fprog = peek(u8, fig + 0x1f)
	}
	elem := person_elem(c)
	ai_mode, ai_arg, ai_done, ai_tx, ai_ty := -1, -1, -1, -1, -1
	k, cmd, sub, saved, cnt, carry, carry_n := -1, -1, -1, -1, -1, -1, -1
	land := -1
	// Needs and family columns (r_needs2): person +0x126 food, +0x128 sleep, +0x12a life,
	// +0x130/+0x131 conversation/religion, +0x124 freeze, ai+0xfc failed command, +0x11c
	// pending order, +0x138 gear bits, +0x13e beer units; human record H = elem: +4 home,
	// +6 workplace, +0xc spouse, +0xe mother/child link, +0x20 wants to marry, +0x22 birth
	// order, +0x25..0x29 characteristics and bonus points (hex).
	food, sleep, life, conv, relig, freeze, failed, order, gear, beer := -1, -1, -1, -1, -1, -1, -1, -1, -1, -1
	home, work, spouse, link, wants, birth := -1, -1, -1, -1, -1, -1
	chars: [16]u8
	chars_s := "-"
	if elem != 0 {
		person := elem + 0x170
		food = int(peek(u16, person + 0x126)); sleep = int(peek(u16, person + 0x128)); life = int(peek(u8, person + 0x12a))
		conv = int(peek(u8, person + 0x130)); relig = int(peek(u8, person + 0x131)); freeze = int(peek(u16, person + 0x124))
		failed = int(peek(i32, person + 0x100)); order = int(peek(i32, person + 0x11c))
		gear = int(peek(u16, person + 0x138)); beer = int(peek(u8, person + 0x13e))
		home = int(peek(u16, elem + 4)); work = int(peek(u16, elem + 6)); spouse = int(peek(u16, elem + 0xc))
		link = int(peek(u16, elem + 0xe)); wants = int(peek(u8, elem + 0x20)); birth = int(peek(u16, elem + 0x22))
		chars_s = hex_string(elem + 0x25, 5, chars[:])
	}
	if elem != 0 {
		person := elem + 0x170
		ai := elem + 0x174
		ai_mode = int(peek(i32, ai + 0x100))
		ai_arg = int(peek(u16, ai + 0x106))
		ai_done = int(peek(u8, ai + 0x108))
		ai_tx = int(peek(i16, ai + 0x10a)); ai_ty = int(peek(i16, ai + 0x10c))
		for kk := 8; kk >= 1; kk -= 1 {
			rec := ai + uintptr(kk * 0x1c)
			if peek(u32, rec) != 0 {
				k = kk
				cmd = int(peek(i32, rec)); sub = int(peek(i32, rec + 8))
				saved = int(peek(i32, rec + 0xc)); cnt = int(peek(i32, rec + 0x18))
				break
			}
		}
		carry = int(peek(u8, person + 0x151)); carry_n = int(peek(u8, person + 0x152))
		land = marks_at(ai_tx, ai_ty)
	}
	log_printf(&logs[L_CREATURES], "%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%s",
		step, t, idx, peek(u16, c + 4), peek(u16, c + 6), peek(u8, c + 3), peek(u8, c), peek(u8, c + 1), peek(u8, c + 2),
		peek(u8, c + 0x24), peek(u16, c + 0x28), peek(u16, c + 0x2a),
		fx, fy, fflags, fdir, fspeed, fturn, fprog,
		peek(u8, c + 0xe), peek(u16, c + 0x10), peek(u16, c + 0x12), peek(u16, c + 0x14),
		peek(u16, c + 0x30), peek(u16, c + 0x32), peek(u16, c + 0x34), peek(u16, c + 0x40), peek(u8, c + 0x44), peek(u16, c + 0x46),
		ai_mode, ai_arg, ai_done, ai_tx, ai_ty, k, cmd, sub, saved, cnt, carry, carry_n, land,
		food, sleep, life, conv, relig, freeze, failed, order, gear, beer, home, work, spouse, link, wants, birth, chars_s)
	if raw_on {
		l := &logs[L_RAW]
		cp, _ := creature_pool()
		buffer: [64]u8
		log_bytes(l, fmt.bprintf(buffer[:], "%d %d creature=", step, idx))
		log_hex(l, c, min(int(cp.size), 0x80))
		if fig != 0 {
			fp, _ := indirect_pool(FIGURES)
			log_bytes(l, " figure=")
			log_hex(l, fig, min(int(fp.size), 0x40))
		}
		if elem != 0 {
			hp, _ := indirect_pool(HUMANS)
			log_bytes(l, " person=")
			if int(hp.size) > 0x170 { log_hex(l, elem + 0x170, min(int(hp.size) - 0x170, 0x200)) }
		}
		log_bytes(l, "\n")
	}
}

house_rows :: proc(step, t: u32) {
	p, ok := indirect_pool(HOUSES)
	if !ok { return }
	top := min(p.max, MAX_HOUSES - 1)
	for i in 0 ..= top {
		h := pool_at(p, i)
		s: House_Snap
		s.active = peek(u8, h) != 0
		if s.active {
			s.flags = peek(u8, h); s.type = peek(u16, h + 2)
			for r in 0 ..< 8 { s.stock[r] = peek(u16, h + 0x54 + uintptr(2 * r)) }
			s.anim = peek(u32, h + 0x64); s.idle = peek(u16, h + 0x6e); s.count = peek(u32, h + 0x70)
			s.wear = peek(u32, h + 0x68); s.oil = peek(u8, h + 0x6c); s.families = peek(u8, h + 0x4c)
		}
		if s != house_cache[i] || (house_snapshot_due && s.active) {
			house_cache[i] = s
			log_printf(&logs[L_HOUSES], "%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d",
				step, t, i, s.flags, s.type, s.stock[0], s.stock[1], s.stock[2], s.stock[3],
				s.stock[4], s.stock[5], s.stock[6], s.stock[7], s.anim, s.idle, s.count,
				(s.wear >> 16) & 0xff, s.wear >> 24, s.oil, s.families)
		}
	}
	house_snapshot_due = false
}

cell_rows :: proc(step, t: u32) {
	if !cells_on { return }
	i := 0
	for y in cells_y0 ..= cells_y1 {
		for x in cells_x0 ..= cells_x1 {
			v := u16(marks_at(x, y))
			if v != cell_cache[i] || cells_snapshot_due {
				log_printf(&logs[L_CELLS], "%d,%d,%d,%d,%d,%d", step, t, x, y, -1 if cells_snapshot_due else int(cell_cache[i]), v)
				cell_cache[i] = v
			}
			i += 1
		}
	}
	cells_snapshot_due = false
}

apply_keeps :: proc() {
	if keep_count == 0 { return }
	p, ok := indirect_pool(HOUSES)
	if !ok { return }
	for i in 0 ..< keep_count {
		k := keeps[i]
		if k.house < 0 || k.house > p.max || k.row < 0 || k.row > 7 { continue }
		h := pool_at(p, k.house)
		if peek(u8, h) == 0 { continue }
		poke(u16, h + 0x54 + uintptr(2 * k.row), u16(k.value))
	}
}

steps_since_flush := 0

probe_step :: proc "c" () {
	context = runtime.default_context()
	world := peek(uintptr, WORLD_PTR)
	if world == 0 { return }
	if logging {
		step := peek(u32, world + 8)
		t := time_ms()
		log_printf(&logs[L_TICKS], "%d,%d,%d,%d,%d,%d,%d", step, t, qpc_us(), peek(u32, world + 4), peek(u32, world), peek(u32, world + 0xc), frame_counter)
		if cp, ok := creature_pool(); ok {
			for i in 0 ..= cp.max {
				c := pool_at(cp, i)
				if peek(u8, c) == 0 || !creature_watched(i, c) { continue }
				creature_row(step, t, i, c)
			}
		}
		house_rows(step, t)
		cell_rows(step, t)
		steps_since_flush += 1
		if steps_since_flush >= 12 {
			steps_since_flush = 0
			for i in 0 ..< LOG_COUNT { log_flush(&logs[i]) }
		}
	}
	apply_keeps()
}

probe_frame :: proc "c" () {
	context = runtime.default_context()
	frame_counter += 1
	if !logging || frame_watch_count == 0 { return }
	world := peek(uintptr, WORLD_PTR)
	if world == 0 { return }
	cp, ok := creature_pool()
	if !ok { return }
	l := &logs[L_FRAMES]
	buffer: [96]u8
	log_room(l, 2048)
	log_bytes(l, fmt.bprintf(buffer[:], "%d,%d,%d,%d,%d", frame_counter, time_ms(), qpc_us(), peek(u32, world + 8), peek(u32, world + 0xc)))
	for i in 0 ..< 4 {
		if i >= frame_watch_count || frame_watch[i] > cp.max {
			log_bytes(l, ",-1,-1,-1,-1,-1,-1,-1")
			continue
		}
		c := pool_at(cp, frame_watch[i])
		fig := figure_of(c)
		prog, x, y := -1, -1, -1
		if fig != 0 { prog = int(peek(u8, fig + 0x1f)); x = int(peek(u16, fig + 8)); y = int(peek(u16, fig + 0xa)) }
		log_bytes(l, fmt.bprintf(buffer[:], ",%d,%d,%d,%d,%d,%d,%d", frame_watch[i], peek(u16, c + 0x10), peek(u16, c + 0x12), peek(u16, c + 0x14), prog, x, y))
	}
	log_bytes(l, "\n")
}

// ---------------------------------------------------------------------------------------------
// Static dumps: names and raw records, for decoding offline.

printable :: proc(address: uintptr, limit: int, out: []u8) -> string {
	n := 0
	for i in 0 ..< limit {
		b := peek(u8, address + uintptr(i))
		if b == 0 || n >= len(out) { break }
		out[n] = b if b >= 32 && b < 127 else '?'
		n += 1
	}
	return string(out[:n])
}

hex_string :: proc(address: uintptr, count: int, out: []u8) -> string {
	digits := "0123456789abcdef"
	n := 0
	for i in 0 ..< count {
		if n + 2 > len(out) { break }
		b := peek(u8, address + uintptr(i))
		out[n] = digits[b >> 4]; out[n + 1] = digits[b & 15]
		n += 2
	}
	return string(out[:n])
}

dump :: proc(name: string) {
	buffer: [128]u8
	file_name := fmt.bprintf(buffer[:], "%s_dump.txt", name)
	file := win.CreateFileW(output_path(file_name), win.GENERIC_WRITE, win.FILE_SHARE_READ, nil, win.CREATE_ALWAYS, 0, nil)
	if file == win.INVALID_HANDLE_VALUE { return }
	defer win.CloseHandle(file)
	line :: proc(file: win.HANDLE, format: string, args: ..any) {
		@(static) text: [8192]u8
		s := fmt.bprintf(text[:len(text) - 1], format, ..args)
		n := len(s)
		text[n] = '\n'
		written: win.DWORD
		win.WriteFile(file, raw_data(text[:]), win.DWORD(n + 1), &written, nil)
	}
	world := peek(uintptr, WORLD_PTR)
	if world != 0 {
		line(file, "world 0x%08x deadline %d timer %d step %d speed %d now %d", world, peek(u32, world), peek(u32, world + 4), peek(u32, world + 8), peek(u32, world + 0xc), time_ms())
	}
	line(file, "map %dx%d", peek(i32, MAP_W), peek(i32, MAP_H))
	name_buffer: [64]u8
	hex_buffer: [4096]u8
	house_types := peek(uintptr, HOUSE_TYPES)
	if hp, ok := indirect_pool(HOUSES); ok {
		line(file, "houses: elem size 0x%x, indices %d..%d", hp.size, hp.min, hp.max)
		for i in 0 ..= hp.max {
			h := pool_at(hp, i)
			if peek(u8, h) == 0 { continue }
			type := uintptr(peek(u16, h + 2))
			rec := house_types + type * 0x6b8
			rows := int(peek(u16, rec + 0x110))
			line(file, "house %d type %d name '%s' rows %d raw %s", i, type, printable(rec, 48, name_buffer[:]), rows, hex_string(h, min(int(hp.size), 0x100), hex_buffer[:]))
			for r in 0 ..< min(rows, 8) {
				row := rec + 0x114 + uintptr(16 * r)
				line(file, "  row %d dir %d good %d capacity %d pileflag %d", r, peek(u8, row), peek(u16, row + 2), peek(u16, row + 4), peek(u16, row + 6))
			}
			line(file, "  type raw %s", hex_string(rec, 0x60, hex_buffer[:]))
		}
	}
	creature_types := peek(uintptr, CREATURE_TYPES)
	if cp, ok := creature_pool(); ok {
		fp, _ := indirect_pool(FIGURES)
		hp, _ := indirect_pool(HUMANS)
		line(file, "creatures: elem size 0x%x, indices %d..%d; figures elem 0x%x; humans elem 0x%x", cp.size, cp.min, cp.max, fp.size, hp.size)
		for i in 0 ..= cp.max {
			c := pool_at(cp, i)
			if peek(u8, c) == 0 { continue }
			type := uintptr(peek(u16, c + 4))
			fig := figure_of(c)
			x, y := -1, -1
			if fig != 0 { x = int(peek(u16, fig + 8)); y = int(peek(u16, fig + 0xa)) }
			line(file, "creature %d type %d '%s' job %d player %d at %d,%d human %v raw %s", i, type,
				printable(creature_types + type * 0x1d4, 48, name_buffer[:]), peek(u16, c + 6), peek(u8, c + 3), x, y, is_human(c),
				hex_string(c, min(int(cp.size), 0x100), hex_buffer[:]))
			if fig != 0 { line(file, "  figure raw %s", hex_string(fig, min(int(fp.size), 0x60), hex_buffer[:])) }
			if elem := person_elem(c); elem != 0 && hp.size > 0x170 {
				line(file, "  person raw(+0x170) %s", hex_string(elem + 0x170, min(int(hp.size) - 0x170, 0x400), hex_buffer[:]))
			}
		}
	}
	anims := peek(uintptr, ANIMS)
	if anims != 0 {
		for i in 0 ..< MAX_ANIMS {
			if !anim_seen[i] { continue }
			a := anims + uintptr(i) * 0x104
			line(file, "anim %d '%s' f32 %d speed %d steps_per_frame %d frames %d replays %d events %d f3e %d f3f %d raw %s", i,
				printable(a, 0x31, name_buffer[:]), peek(u16, a + 0x32), peek(u16, a + 0x34), peek(u16, a + 0x36),
				peek(u16, a + 0x38), peek(u8, a + 0x3a), peek(u16, a + 0x3c), peek(u8, a + 0x3e), peek(u8, a + 0x3f),
				hex_string(a, 0x50, hex_buffer[:]))
		}
	}
	landscape_types := peek(uintptr, LANDSCAPE_TYPES)
	if landscape_types != 0 {
		for i in 0 ..< 1024 {
			if !land_seen[i] { continue }
			line(file, "landscape %d '%s'", i, printable(landscape_types + uintptr(i) * 0x6c, 48, name_buffer[:]))
		}
	}
}

MAX_ANIMS :: 8192
anim_seen: [MAX_ANIMS]bool
land_seen: [1024]bool

// Remember which animations and landscape elements were in use, for the dump's name lists.
note_seen :: proc "contextless" () {
	if cp, ok := creature_pool(); ok {
		for i in 0 ..= cp.max {
			c := pool_at(cp, i)
			if peek(u8, c) == 0 { continue }
			a := int(peek(u16, c + 0x10))
			if a < MAX_ANIMS { anim_seen[a] = true }
			a = int(peek(u16, c + 0x30))
			if a < MAX_ANIMS { anim_seen[a] = true }
		}
	}
	if cells_on {
		for y in cells_y0 ..= cells_y1 {
			for x in cells_x0 ..= cells_x1 {
				v := marks_at(x, y)
				if v >= 0 && v != 0xffff && v & 0x8000 == 0 { land_seen[v & 0x3ff] = true }
			}
		}
	}
}

// ---------------------------------------------------------------------------------------------
// Frame capture (the overlay's BMP writer).

save_bmp :: proc(name: string) -> bool {
	display := peek(uintptr, peek(uintptr, APP_DISPLAY) + 0xc) if peek(uintptr, APP_DISPLAY) != 0 else 0
	if display == 0 { return false }
	surface := peek(uintptr, display + 0x1c)
	if surface == 0 { return false }
	vtable := peek([^]rawptr, surface)
	get_dc := cast(proc "stdcall" (surface: uintptr, dc: ^win.HDC) -> i32)vtable[0x44 / 4]
	release_dc := cast(proc "stdcall" (surface: uintptr, dc: win.HDC) -> i32)vtable[0x68 / 4]
	// IDirectDrawSurface7::GetSurfaceDesc (0x58) for the size: DDSURFACEDESC2 is 124 bytes,
	// dwHeight at +8, dwWidth at +12.
	get_desc := cast(proc "stdcall" (surface: uintptr, desc: rawptr) -> i32)vtable[0x58 / 4]
	desc: [124]u8
	(^u32)(&desc[0])^ = 124
	if get_desc(surface, &desc[0]) != 0 { return false }
	height := i32((^u32)(&desc[8])^)
	width := i32((^u32)(&desc[12])^)
	source: win.HDC
	if get_dc(surface, &source) != 0 { return false }
	defer release_dc(surface, source)
	info := win.BITMAPINFO{bmiHeader = {
		biSize = size_of(win.BITMAPINFOHEADER), biWidth = width, biHeight = -height,
		biPlanes = 1, biBitCount = 24, biCompression = win.BI_RGB,
	}}
	bits: rawptr
	memory := win.CreateCompatibleDC(source)
	bitmap := win.CreateDIBSection(memory, &info, win.DIB_RGB_COLORS, &bits, nil, 0)
	if bitmap == nil { win.DeleteDC(memory); return false }
	old := win.SelectObject(memory, win.HGDIOBJ(bitmap))
	win.BitBlt(memory, 0, 0, width, height, source, 0, 0, win.SRCCOPY)
	stride := (width * 3 + 3) &~ 3
	image_size := u32(stride * height)
	header: [54]u8
	put :: proc(b: []u8, at: int, value: u32, n: int) {
		for i in 0 ..< n { b[at + i] = u8(value >> (8 * uint(i))) }
	}
	header[0] = 'B'; header[1] = 'M'
	put(header[:], 2, 54 + image_size, 4)
	put(header[:], 10, 54, 4)
	put(header[:], 14, 40, 4)
	put(header[:], 18, u32(width), 4)
	put(header[:], 22, transmute(u32)(-height), 4)
	put(header[:], 26, 1, 2)
	put(header[:], 28, 24, 2)
	put(header[:], 34, image_size, 4)
	file := win.CreateFileW(output_path(name), win.GENERIC_WRITE, 0, nil, win.CREATE_ALWAYS, 0, nil)
	if file != win.INVALID_HANDLE_VALUE {
		written: win.DWORD
		win.WriteFile(file, raw_data(header[:]), 54, &written, nil)
		win.WriteFile(file, bits, win.DWORD(image_size), &written, nil)
		win.CloseHandle(file)
	}
	win.SelectObject(memory, old)
	win.DeleteObject(win.HGDIOBJ(bitmap))
	win.DeleteDC(memory)
	return true
}

// ---------------------------------------------------------------------------------------------
// Virtual cursor and posted button messages.

game_window: win.HWND
virtual_x: i32 = 400
virtual_y: i32 = 300
offset_x, offset_y: i32
offset_ready := false
calibrate := true
cursor_calls := 0
calibrated_at := 0

Found_Window :: struct { pid: win.DWORD, hwnd: win.HWND }

find_window_callback :: proc "system" (hwnd: win.HWND, param: win.LPARAM) -> win.BOOL {
	found := (^Found_Window)(uintptr(param))
	pid: win.DWORD
	win.GetWindowThreadProcessId(hwnd, &pid)
	if pid == found.pid && win.IsWindowVisible(hwnd) {
		found.hwnd = hwnd
		return false
	}
	return true
}

// The game, and DDrawCompat's borderless fullscreen (which minimises the window), react to
// losing the focus. The window is subclassed so that it never hears of it: the game keeps
// running, drawing and reading the virtual cursor while another window has the focus.
previous_window_proc: rawptr
keep_active := true

window_proc :: proc "system" (hwnd: win.HWND, msg: u32, wparam: win.WPARAM, lparam: win.LPARAM) -> win.LRESULT {
	if keep_active {
		switch msg {
		case 0x1c: if wparam == 0 { return 0 }          // WM_ACTIVATEAPP (deactivated)
		case 0x06: if wparam & 0xffff == 0 { return 0 } // WM_ACTIVATE WA_INACTIVE
		case 0x86: if wparam == 0 { return 1 }          // WM_NCACTIVATE false
		case 0x08: return 0                             // WM_KILLFOCUS
		}
	}
	return CallWindowProcA(previous_window_proc, hwnd, msg, wparam, lparam)
}

ensure_window :: proc "contextless" () {
	if game_window != nil && win.IsWindow(game_window) { return }
	found := Found_Window{pid = win.GetCurrentProcessId()}
	win.EnumWindows(find_window_callback, win.LPARAM(uintptr(&found)))
	game_window = found.hwnd
	if game_window != nil {
		previous_window_proc = rawptr(uintptr(SetWindowLongA(game_window, -4, i32(uintptr(rawptr(window_proc))))))
	}
	if game_window != nil && !offset_ready {
		origin := win.POINT{0, 0}
		ClientToScreen(game_window, &origin)
		offset_x = origin.x; offset_y = origin.y
		offset_ready = true
	}
}

// Whatever origin the game subtracts from the cursor (0x497fd0), learn it from the mouse
// position the game stored for the point the hook last returned. Only a stored position that
// changed counts: in videos and while loading the game reads the cursor without storing it.
returned_x, returned_y: i32
last_mouse_x, last_mouse_y: i32 = -99999, -99999

calibrate_cursor :: proc "contextless" () {
	if !calibrate || cursor_calls == calibrated_at { return }
	mouse := peek(uintptr, MOUSE)
	if mouse == 0 { return }
	mx := peek(i32, mouse + 0x10); my := peek(i32, mouse + 0x14)
	if mx == last_mouse_x && my == last_mouse_y {
		// Stuck at a clamp (the window was minimised, or the guess was far off): start again
		// from the window's client origin.
		if (mx != virtual_x || my != virtual_y) && cursor_calls - calibrated_at > 30 && game_window != nil && !win.IsIconic(game_window) {
			origin := win.POINT{0, 0}
			ClientToScreen(game_window, &origin)
			offset_x = origin.x; offset_y = origin.y
			calibrated_at = cursor_calls
		}
		return
	}
	last_mouse_x = mx; last_mouse_y = my
	calibrated_at = cursor_calls
	offset_x = returned_x - mx
	offset_y = returned_y - my
}

Input_Kind :: enum { Click, Right_Click, Move, Wait, Key }
Input :: struct { kind: Input_Kind, x, y, ms: i32 }
inputs: [128]Input
input_head, input_tail: int
input_phase := 0
input_next_ms: u32

post_mouse :: proc "contextless" (msg: u32, wparam: uintptr) {
	ensure_window()
	if game_window == nil { return }
	lparam := win.LPARAM((int(virtual_y) << 16) | (int(virtual_x) & 0xffff))
	PostMessageA(game_window, msg, win.WPARAM(wparam), lparam)
}

PHASE_MS :: 90

run_inputs :: proc() {
	now := time_ms()
	if input_head == input_tail || i32(now - input_next_ms) < 0 { return }
	in_ := inputs[input_head % len(inputs)]
	switch in_.kind {
	case .Wait:
		if input_phase == 0 { input_phase = 1; input_next_ms = now + u32(in_.ms); return }
	case .Move:
		if input_phase == 0 {
			virtual_x = in_.x; virtual_y = in_.y
			post_mouse(0x200, 0)
			input_phase = 1; input_next_ms = now + PHASE_MS; return
		}
	case .Click, .Right_Click:
		down := u32(0x201) if in_.kind == .Click else 0x204
		bit := uintptr(1) if in_.kind == .Click else 2
		switch input_phase {
		case 0:
			virtual_x = in_.x; virtual_y = in_.y
			post_mouse(0x200, 0)
			input_phase = 1; input_next_ms = now + 2 * PHASE_MS; return
		case 1:
			virtual_buttons |= u32(bit)
			post_mouse(down, bit)
			input_phase = 2; input_next_ms = now + PHASE_MS; return
		case 2:
			virtual_buttons &~= u32(bit)
			post_mouse(down + 1, 0)
			input_phase = 3; input_next_ms = now + PHASE_MS; return
		}
	case .Key:
		ensure_window()
		if game_window != nil {
			scan := win.LPARAM(win.MapVirtualKeyW(u32(in_.x), 0))
			if input_phase == 0 {
				PostMessageA(game_window, 0x100, win.WPARAM(in_.x), 1 | (scan << 16))
				input_phase = 1; input_next_ms = now + PHASE_MS; return
			}
			if input_phase == 1 {
				PostMessageA(game_window, 0x101, win.WPARAM(in_.x), win.LPARAM(transmute(i32)(u32(1) | u32(scan << 16) | 0xc0000000)))
				input_phase = 2; input_next_ms = now + PHASE_MS; return
			}
		}
	}
	mark("input done %v %d %d", in_.kind, in_.x, in_.y)
	input_phase = 0
	input_head += 1
}

push_input :: proc(in_: Input) {
	if input_tail - input_head >= len(inputs) { return }
	inputs[input_tail % len(inputs)] = in_
	input_tail += 1
}

// ---------------------------------------------------------------------------------------------
// Requests: `probe.request` next to the DLL, one command per line, deleted once read.

next_field :: proc(s: ^string) -> string {
	t := s^
	i := 0
	for i < len(t) && (t[i] == ' ' || t[i] == '\t') { i += 1 }
	j := i
	for j < len(t) && t[j] != ' ' && t[j] != '\t' { j += 1 }
	s^ = t[j:]
	return t[i:j]
}

number :: proc(s: ^string, fallback := 0) -> int {
	f := next_field(s)
	if len(f) == 0 { return fallback }
	v, ok := strconv.parse_int(f)
	return v if ok else fallback
}

command :: proc(text: string) {
	rest := text
	word := next_field(&rest)
	switch word {
	case "":
	case "log":
		what := next_field(&rest)
		if what == "start" { logs_start(next_field(&rest)) } else { logs_stop() }
	case "raw":
		raw_on = next_field(&rest) == "on"
	case "watch":
		first := next_field(&rest)
		if first == "all" {
			watch_all = true
			watch_player = number(&rest, 0)
		} else {
			watch_all = false
			watch_count = 0
			v, ok := strconv.parse_int(first)
			for ok && watch_count < MAX_WATCH {
				watch[watch_count] = v; watch_count += 1
				f := next_field(&rest)
				v, ok = strconv.parse_int(f)
			}
		}
	case "fwatch":
		frame_watch_count = 0
		for frame_watch_count < 4 {
			f := next_field(&rest)
			v, ok := strconv.parse_int(f)
			if !ok { break }
			frame_watch[frame_watch_count] = v; frame_watch_count += 1
		}
	case "speed":
		world := peek(uintptr, WORLD_PTR)
		if world != 0 { poke(u32, world + 0xc, u32(number(&rest, 1))) }
	case "poke":
		address := uintptr(number(&rest)); size := number(&rest, 4); value := number(&rest)
		if address >= 0x10000 {
			switch size {
			case 1: poke(u8, address, u8(value))
			case 2: poke(u16, address, u16(value))
			case: poke(u32, address, u32(value))
			}
		}
	case "pokep", "pokeh":
		// pokep IDX OFF SIZE VALUE: creature IDX's person block (human elem + 0x170) + OFF; a
		// negative OFF reaches the human record (OFF -0x170 = elem). pokeh HOUSE OFF SIZE VALUE.
		idx := number(&rest, -1); off := number(&rest); size := number(&rest, 4); value := number(&rest)
		base: uintptr
		if word == "pokep" {
			if cp, ok := creature_pool(); ok && idx >= 0 && idx <= cp.max {
				if elem := person_elem(pool_at(cp, idx)); elem != 0 { base = elem + 0x170 }
			}
		} else if p, ok := indirect_pool(HOUSES); ok && idx >= 0 && idx <= p.max {
			base = pool_at(p, idx)
		}
		if base == 0 { out_line("%s: no such object %d", word, idx); break }
		address := uintptr(int(base) + off)
		switch size {
		case 1: poke(u8, address, u8(value))
		case 2: poke(u16, address, u16(value))
		case: poke(u32, address, u32(value))
		}
		out_line("%s %d 0x%x -> 0x%08x = %d", word, idx, off, address, value)
	case "peek":
		address := uintptr(number(&rest)); count := min(number(&rest, 16), 1024)
		if address >= 0x10000 {
			hex: [2048]u8
			out_line("peek 0x%08x %s", address, hex_string(address, count, hex[:]))
		}
	case "keep":
		if keep_count < len(keeps) {
			keeps[keep_count] = {number(&rest, -1), number(&rest, -1), number(&rest, 0)}
			keep_count += 1
		}
	case "unkeep":
		keep_count = 0
	case "setstock":
		house := number(&rest, -1); row := number(&rest, -1); value := number(&rest, 0)
		if p, ok := indirect_pool(HOUSES); ok && house >= 0 && house <= p.max && row >= 0 && row < 8 {
			poke(u16, pool_at(p, house) + 0x54 + uintptr(2 * row), u16(value))
		}
	case "cells":
		x0 := next_field(&rest)
		if x0 == "off" { cells_on = false; break }
		cells_x0, _ = strconv.parse_int(x0)
		cells_y0 = number(&rest); cells_x1 = number(&rest); cells_y1 = number(&rest)
		if (cells_x1 - cells_x0 + 1) * (cells_y1 - cells_y0 + 1) <= len(cell_cache) && cells_x1 >= cells_x0 && cells_y1 >= cells_y0 {
			cells_on = true
			cells_snapshot_due = true
		}
	case "dump":
		note_seen()
		dump(next_field(&rest))
	case "shot":
		buffer: [128]u8
		ok := save_bmp(fmt.bprintf(buffer[:], "%s.bmp", next_field(&rest)))
		out_line("shot %v", ok)
	case "click": push_input({.Click, i32(number(&rest)), i32(number(&rest)), 0})
	case "rclick": push_input({.Right_Click, i32(number(&rest)), i32(number(&rest)), 0})
	case "move": push_input({.Move, i32(number(&rest)), i32(number(&rest)), 0})
	case "wait": push_input({.Wait, 0, 0, i32(number(&rest, 500))})
	case "key": push_input({.Key, i32(number(&rest)), 0, 0})
	case "calibrate":
		calibrate = next_field(&rest) != "off"
	case "restore":
		ensure_window()
		if game_window != nil { ShowWindow(game_window, 9) } // SW_RESTORE
	case "keepactive":
		keep_active = next_field(&rest) != "off"
	case "mark":
		mark("%s", rest)
	case:
		out_line("unknown command: %s", text)
	}
	mark("cmd %s", text)
}

poll_requests :: proc() {
	path := output_path("probe.request")
	if win.GetFileAttributesW(path) == win.INVALID_FILE_ATTRIBUTES { return }
	file := win.CreateFileW(path, win.GENERIC_READ, 0, nil, win.OPEN_EXISTING, 0, nil)
	if file == win.INVALID_HANDLE_VALUE { return } // still being written
	text: [8192]u8
	got: win.DWORD
	win.ReadFile(file, raw_data(text[:]), win.DWORD(len(text)), &got, nil)
	win.CloseHandle(file)
	win.DeleteFileW(output_path("probe.request"))
	s := string(text[:got])
	start := 0
	for i in 0 ..= len(s) {
		if i == len(s) || s[i] == '\n' || s[i] == '\r' {
			if i > start { command(s[start:i]) }
			start = i + 1
		}
	}
}

last_poll_ms: u32
last_status_ms: u32

write_status :: proc() {
	buffer: [1024]u8
	world := peek(uintptr, WORLD_PTR)
	mouse := peek(uintptr, MOUSE)
	s := fmt.bprintf(buffer[:], "t %d screen %d world 0x%08x step %d timer %d speed %d frame %d logging %v %s window %v virtual %d,%d offset %d,%d mouse %d,%d cursor_calls %d inputs %d\n",
		time_ms(), peek(i32, SCREEN_STATE), world, peek(u32, world + 8) if world != 0 else 0,
		peek(u32, world + 4) if world != 0 else 0, peek(u32, world + 0xc) if world != 0 else 0, frame_counter,
		logging, string(log_name_buffer[:log_name_len]), game_window != nil, virtual_x, virtual_y, offset_x, offset_y,
		peek(i32, mouse + 0x10) if mouse != 0 else -1, peek(i32, mouse + 0x14) if mouse != 0 else -1,
		cursor_calls, input_tail - input_head)
	write_file("probe_status.txt", transmute([]u8)s, false)
}

pump :: proc() {
	now := time_ms()
	ensure_window()
	calibrate_cursor()
	run_inputs()
	if now - last_poll_ms >= 100 {
		last_poll_ms = now
		poll_requests()
		note_seen()
	}
	if now - last_status_ms >= 500 {
		last_status_ms = now
		write_status()
	}
}

// ---------------------------------------------------------------------------------------------
// Hooks. One RWX block holds the original IAT values, the current handler of each hook (so a
// newer build loaded later re-points them without unhooking), the two call-site thunks and the
// IAT stubs.

BLOCK_MAGIC :: 0x31425250 // "PRB1"
B_ORIG_PEEK :: 0x04
B_ORIG_GETCURSOR :: 0x08
B_ORIG_SETCURSOR :: 0x0c
B_ORIG_CLIP :: 0x10
B_H_STEP :: 0x14
B_H_FRAME :: 0x18
B_H_PEEK :: 0x1c
B_H_GETCURSOR :: 0x20
B_H_SETCURSOR :: 0x24
B_H_CLIP :: 0x28
B_STEP_THUNK :: 0x40
B_FRAME_THUNK :: 0x60
B_STUB_PEEK :: 0x90
B_STUB_GETCURSOR :: 0x98
B_STUB_SETCURSOR :: 0xa0
B_STUB_CLIP :: 0xa8
B_ORIG_GETKEYSTATE :: 0x2c
B_H_GETKEYSTATE :: 0x30
B_STUB_GETKEYSTATE :: 0xb0
BLOCK_SIZE :: 0x100

block: uintptr

hook_peek :: proc "system" (msg: rawptr, hwnd: win.HWND, first, last, remove: u32) -> win.BOOL {
	context = runtime.default_context()
	pump()
	original := cast(proc "system" (msg: rawptr, hwnd: win.HWND, first, last, remove: u32) -> win.BOOL)peek(rawptr, block + B_ORIG_PEEK)
	return original(msg, hwnd, first, last, remove)
}

hook_getcursor :: proc "system" (point: ^win.POINT) -> win.BOOL {
	cursor_calls += 1
	if point != nil {
		point.x = virtual_x + offset_x
		point.y = virtual_y + offset_y
		returned_x = point.x; returned_y = point.y
	}
	return true
}

// The game warps and clips the real cursor while it holds the mouse; the virtual cursor
// needs neither, and the remote user keeps their own cursor.
hook_setcursor :: proc "system" (x, y: i32) -> win.BOOL { return true }
hook_clip :: proc "system" (rect: rawptr) -> win.BOOL { return true }

// The cursor update (0x498122..) reads the buttons with GetKeyState every loop and overwrites
// what the window procedure stored, so the virtual buttons answer there too.
virtual_buttons: u32 // bit 0 left, bit 1 right
hook_getkeystate :: proc "system" (key: i32) -> i16 {
	switch key {
	case 1: return transmute(i16)u16(0x8000) if virtual_buttons & 1 != 0 else 0
	case 2: return transmute(i16)u16(0x8000) if virtual_buttons & 2 != 0 else 0
	case 4: return 0
	}
	original := cast(proc "system" (key: i32) -> i16)peek(rawptr, block + B_ORIG_GETKEYSTATE)
	return original(key)
}

put_u32 :: proc "contextless" (address: uintptr, value: u32) { (^u32)(address)^ = value }

write_block_code :: proc "contextless" (b: uintptr) {
	code := ([^]u8)(rawptr(b))
	// step thunk: call STEP_FN with ecx untouched, then the handler with every register kept
	step := [?]u8{
		0xb8, 0, 0, 0, 0,       // mov eax, STEP_FN
		0xff, 0xd0,             // call eax
		0x60,                   // pushad
		0xa1, 0, 0, 0, 0,       // mov eax, [block + B_H_STEP]
		0xff, 0xd0,             // call eax
		0x61,                   // popad
		0xc3,                   // ret
	}
	for v, i in step { code[B_STEP_THUNK + i] = v }
	put_u32(b + B_STEP_THUNK + 1, STEP_FN)
	put_u32(b + B_STEP_THUNK + 9, u32(b + B_H_STEP))
	frame := [?]u8{
		0xff, 0x74, 0x24, 0x0c, // push dword [esp+12]  (y)
		0xff, 0x74, 0x24, 0x0c, // push dword [esp+12]  (x)
		0xff, 0x74, 0x24, 0x0c, // push dword [esp+12]  (bitmap)
		0xb8, 0, 0, 0, 0,       // mov eax, UPLOAD
		0xff, 0xd0,             // call eax
		0x60,                   // pushad
		0xa1, 0, 0, 0, 0,       // mov eax, [block + B_H_FRAME]
		0xff, 0xd0,             // call eax
		0x61,                   // popad
		0xc2, 0x0c, 0x00,       // ret 12
	}
	for v, i in frame { code[B_FRAME_THUNK + i] = v }
	put_u32(b + B_FRAME_THUNK + 13, UPLOAD)
	put_u32(b + B_FRAME_THUNK + 21, u32(b + B_H_FRAME))
	stubs := [4][2]uintptr{{B_STUB_PEEK, B_H_PEEK}, {B_STUB_GETCURSOR, B_H_GETCURSOR}, {B_STUB_SETCURSOR, B_H_SETCURSOR}, {B_STUB_CLIP, B_H_CLIP}}
	for s in stubs { write_stub(b, s[0], s[1]) }
}

write_stub :: proc "contextless" (b: uintptr, stub: uintptr, slot: uintptr) {
	code := ([^]u8)(rawptr(b))
	code[stub] = 0xa1 // mov eax, [handler slot]
	put_u32(b + stub + 1, u32(b + slot))
	code[stub + 5] = 0xff; code[stub + 6] = 0xe0 // jmp eax
}

// Hooks added after the first release of the block: installed by whichever build first finds
// them missing, so a newer build can be loaded into a game hooked by an older one.
install_extra_hooks :: proc "contextless" (b: uintptr) {
	if peek(uintptr, IAT_GETKEYSTATE) != b + B_STUB_GETKEYSTATE {
		write_stub(b, B_STUB_GETKEYSTATE, B_H_GETKEYSTATE)
		put_u32(b + B_ORIG_GETKEYSTATE, u32(peek(uintptr, IAT_GETKEYSTATE)))
		FlushInstructionCache(win.GetCurrentProcess(), rawptr(b), BLOCK_SIZE)
		patch_iat(IAT_GETKEYSTATE, b + B_STUB_GETKEYSTATE)
	}
}

set_handlers :: proc "contextless" (b: uintptr) {
	put_u32(b + B_H_STEP, u32(uintptr(rawptr(probe_step))))
	put_u32(b + B_H_FRAME, u32(uintptr(rawptr(probe_frame))))
	put_u32(b + B_H_PEEK, u32(uintptr(rawptr(hook_peek))))
	put_u32(b + B_H_GETCURSOR, u32(uintptr(rawptr(hook_getcursor))))
	put_u32(b + B_H_SETCURSOR, u32(uintptr(rawptr(hook_setcursor))))
	put_u32(b + B_H_CLIP, u32(uintptr(rawptr(hook_clip))))
	put_u32(b + B_H_GETKEYSTATE, u32(uintptr(rawptr(hook_getkeystate))))
}

// The 32-bit MEMORY_BASIC_INFORMATION: core:sys/windows declares the 64-bit layout.
Memory_Info :: struct {
	base, allocation_base: rawptr,
	allocation_protect:    u32,
	region_size:           uint,
	state, protect, type:  u32,
}

existing_block :: proc "contextless" () -> uintptr {
	site := ([^]u8)(rawptr(uintptr(STEP_CALL)))
	if site[0] != 0xe8 { return 0 }
	target := uintptr(STEP_CALL + 5) + uintptr((^i32)(rawptr(uintptr(STEP_CALL + 1)))^)
	if target == STEP_FN { return 0 }
	b := target - B_STEP_THUNK
	info: Memory_Info
	if win.VirtualQuery(rawptr(b), (^win.MEMORY_BASIC_INFORMATION)(&info), size_of(info)) == 0 || info.state != win.MEM_COMMIT { return 0 }
	if peek(u32, b) != BLOCK_MAGIC { return 0 }
	return b
}

patch_call :: proc "contextless" (site: uintptr, target: uintptr) {
	old: win.DWORD
	win.VirtualProtect(rawptr(site), 5, win.PAGE_EXECUTE_READWRITE, &old)
	(^i32)(rawptr(site + 1))^ = i32(target) - i32(site + 5)
	win.VirtualProtect(rawptr(site), 5, old, &old)
	FlushInstructionCache(win.GetCurrentProcess(), rawptr(site), 5)
}

patch_iat :: proc "contextless" (slot: uintptr, value: uintptr) -> uintptr {
	old: win.DWORD
	win.VirtualProtect(rawptr(slot), 4, win.PAGE_READWRITE, &old)
	previous := peek(uintptr, slot)
	poke(uintptr, slot, value)
	win.VirtualProtect(rawptr(slot), 4, old, &old)
	return previous
}

matches :: proc "contextless" (site: uintptr, expected: [5]u8) -> bool {
	for i in 0 ..< 5 { if peek(u8, site + uintptr(i)) != expected[i] { return false } }
	return true
}

@(init)
install :: proc "contextless" () {
	module: win.HMODULE
	GetModuleHandleExW(4 | 2, rawptr(install), &module) // FROM_ADDRESS | UNCHANGED_REFCOUNT
	n := win.GetModuleFileNameW(module, raw_data(dll_dir[:]), u32(len(dll_dir)))
	for n > 0 && dll_dir[n - 1] != '\\' && dll_dir[n - 1] != '/' { n -= 1 }
	dll_dir_len = int(n)

	if b := existing_block(); b != 0 {
		block = b
		set_handlers(b)
		install_extra_hooks(b)
		win.OutputDebugStringA("probe: took over the running probe's hooks")
		return
	}
	if !matches(STEP_CALL, STEP_CALL_BYTES) || !matches(FRAME_CALL, FRAME_CALL_BYTES) {
		win.OutputDebugStringA("probe: unexpected code at the hook sites, not hooking")
		return
	}
	b := uintptr(win.VirtualAlloc(nil, BLOCK_SIZE, win.MEM_COMMIT | win.MEM_RESERVE, win.PAGE_EXECUTE_READWRITE))
	if b == 0 { return }
	block = b
	put_u32(b, BLOCK_MAGIC)
	write_block_code(b)
	set_handlers(b)
	put_u32(b + B_ORIG_PEEK, u32(patch_iat(IAT_PEEKMESSAGE, b + B_STUB_PEEK)))
	put_u32(b + B_ORIG_GETCURSOR, u32(patch_iat(IAT_GETCURSORPOS, b + B_STUB_GETCURSOR)))
	put_u32(b + B_ORIG_SETCURSOR, u32(patch_iat(IAT_SETCURSORPOS, b + B_STUB_SETCURSOR)))
	put_u32(b + B_ORIG_CLIP, u32(patch_iat(IAT_CLIPCURSOR, b + B_STUB_CLIP)))
	FlushInstructionCache(win.GetCurrentProcess(), rawptr(b), BLOCK_SIZE)
	install_extra_hooks(b)
	patch_call(STEP_CALL, b + B_STEP_THUNK)
	patch_call(FRAME_CALL, b + B_FRAME_THUNK)
	win.OutputDebugStringA("probe: hooked the world step, the frame upload and the cursor")
}
