// grid_overlay is a DLL for the original Cultures.exe (GOG, "Build 227", 2001-06-21) that draws
// the game's own map grid over each in-game frame. Every position comes from the game's own
// projection, read live from its view object, so the picture shows the original's grid, not
// ours. Load it with tools/original_grid/inject.odin; see tools/original_grid/README.md.
//
// Keys (in game): Alt+G cycles off / triangle lattice / hexagon cells; Alt+S saves the frame
// without and with the grid as BMPs next to the DLL and appends the projection numbers to
// grid_overlay.log. (F8 and F9 are the game's own hotkeys.)
package grid_overlay

import "base:runtime"
import "core:fmt"
import win "core:sys/windows"

foreign import gdi32 "system:Gdi32.lib"
foreign import kernel32 "system:Kernel32.lib"

@(default_calling_convention = "system")
foreign gdi32 {
	MoveToEx :: proc(hdc: win.HDC, x, y: i32, previous: rawptr) -> win.BOOL ---
	LineTo :: proc(hdc: win.HDC, x, y: i32) -> win.BOOL ---
	TextOutA :: proc(hdc: win.HDC, x, y: i32, text: [^]u8, count: i32) -> win.BOOL ---
	SetBkMode :: proc(hdc: win.HDC, mode: i32) -> i32 ---
	Polygon :: proc(hdc: win.HDC, points: ^[2]i32, count: i32) -> win.BOOL ---
	GdiFlush :: proc() -> win.BOOL ---
}

NULL_PEN :: 8

@(default_calling_convention = "system")
foreign kernel32 {
	FlushInstructionCache :: proc(process: win.HANDLE, address: rawptr, size: uint) -> win.BOOL ---
	GetModuleHandleExW :: proc(flags: u32, name: rawptr, module: ^win.HMODULE) -> win.BOOL ---
}

// Cultures.exe addresses (image base 0x400000, not relocated). See CULTURES_HOUSE_FORMAT.md,
// "The original's grid", for the disassembly behind each.
HOOK_CALL :: 0x4524f2 // in-game tick: e8 rel32 = call 0x463381, the per-frame upload of the
                      // finished frame bitmap to the back buffer
HOOK_BYTES :: [5]u8{0xe8, 0x8a, 0x0e, 0x01, 0x00}
UPLOAD :: 0x463381    // thiscall (app; bitmap, x, y), callee pops 12 bytes
ELEVATION :: 0x41ce00 // cdecl (x, y) -> al: interpolated terrain height at a fine cell
MAP_VALID :: 0x4bcfd8 // u8
MAP_W :: 0x4bcfdc     // i32, fine cells
MAP_H :: 0x4bcfe0
MAP_HEIGHTS :: 0x4bd02c // u8*, one height per terrain vertex
MAP_FLAGS :: 0x4bd044   // u8*, per fine cell: map object +0x78 (copied by 0x421d38)
MAP_MARKS :: 0x4bd034   // u16*, per fine cell: map object +0x68. 0xffff empty; house n puts
                        // 0x8000|n on its door, 0xc000|n on its own cell, 0xa000|n on extra points
INTERFACE :: 0x4bd834 // game interface; slot 0 is the main view object O, projection at O+0x70
APP_DISPLAY :: 0x4bd8a8 // [[this]+0xc] = display; display+0x1c = back buffer surface
MOUSE :: 0x4cf000     // [[this]+0x10], +0x14 = cursor in frame pixels
SCREEN_STATE :: 0x4bd878 + 0x6c0 // 3 = in game

peek :: #force_inline proc "contextless" ($T: typeid, address: uintptr) -> T {
	return (^T)(address)^
}

View :: struct {
	y_step, x_step, elevation, half: i32, // fixed point x256, except half (pixels)
	zoom:                            u16,
	camera_x, camera_y:              i32,
	viewport_w, viewport_h:          i32,
	origin_x, origin_y:              i32,
	width, height:                   i32, // frame size
	map_w, map_h:                    i32,
	y_float, x_float, e_float:       f32,
}

read_view :: proc "contextless" () -> (v: View, ok: bool) {
	if peek(u8, MAP_VALID) == 0 || peek(uintptr, MAP_HEIGHTS) == 0 { return }
	if peek(i32, SCREEN_STATE) != 3 { return }
	iface := peek(uintptr, INTERFACE)
	if iface == 0 { return }
	o := peek(uintptr, iface)
	if o == 0 { return }
	p := o + 0x70
	v.y_float = peek(f32, p + 0x00)
	v.x_float = peek(f32, p + 0x04)
	v.e_float = peek(f32, p + 0x08)
	v.y_step = peek(i32, p + 0x0c)
	v.x_step = peek(i32, p + 0x10)
	v.elevation = peek(i32, p + 0x14)
	v.half = peek(i32, p + 0x2c)
	v.zoom = peek(u16, p + 0x6c)
	v.camera_x = peek(i32, p + 0x84)
	v.camera_y = peek(i32, p + 0x88)
	v.viewport_w = peek(i32, p + 0xa0)
	v.viewport_h = peek(i32, p + 0xa4)
	v.origin_x = peek(i32, o + 0x04)
	v.origin_y = peek(i32, o + 0x08)
	v.width = peek(i32, o + 0x0c)
	v.height = peek(i32, o + 0x10)
	v.map_w = peek(i32, MAP_W)
	v.map_h = peek(i32, MAP_H)
	ok = v.x_step > 0 && v.y_step > 0 && v.map_w > 0 && v.map_h > 0 && v.width > 0 && v.height > 0
	return
}

elevation_at :: proc "contextless" (x, y: i32) -> i32 {
	game_elevation := cast(proc "c" (x, y: i32) -> i32)rawptr(uintptr(ELEVATION))
	return game_elevation(x, y) & 0xff
}

// The game's cell -> frame pixel transform: 0x40be15 (without its clamp to the world rectangle)
// followed by 0x408b6d (camera, then the x2 zoom about the viewport centre).
cell_screen :: proc "contextless" (v: ^View, x, y: i32) -> [2]i32 {
	h := elevation_at(x, y)
	wx := v.half + ((x * v.x_step + 127) >> 8) + (v.half if y & 1 != 0 else 0)
	wy := ((y * v.y_step + 127) >> 8) - i32(i16((h * v.elevation + 127) >> 8))
	px := wx - v.camera_x
	py := wy - v.camera_y
	for _ in 0 ..< v.zoom {
		px = 2 * px - v.viewport_w / 2
		py = 2 * py - v.viewport_h / 2
	}
	return {px + v.origin_x, py + v.origin_y}
}

// Lattice neighbours below a cell: odd rows sit half a cell right, so the two cells below an
// even-row cell are x-1 and x, below an odd-row cell x and x+1.
below :: proc "contextless" (x, y: i32) -> (left, right: i32) {
	shift := y & 1
	return x - 1 + shift, x + shift
}

Range :: struct { x0, x1, y0, y1: i32 }

visible_range :: proc "contextless" (v: ^View) -> Range {
	// Elevation lifts a cell by at most 255 * factor px, so look that far below the frame.
	lift := (255 * v.elevation + 127) >> 8
	r := Range{
		x0 = (v.camera_x - 2 * v.half) * 256 / v.x_step - 2,
		x1 = (v.camera_x + v.width) * 256 / v.x_step + 2,
		y0 = v.camera_y * 256 / v.y_step - 2,
		y1 = (v.camera_y + v.height + lift) * 256 / v.y_step + 2,
	}
	r.x0 = max(r.x0, 0); r.y0 = max(r.y0, 0)
	r.x1 = min(r.x1, v.map_w - 1); r.y1 = min(r.y1, v.map_h - 1)
	return r
}

MAX_COLS :: 512

// Projected cells of one frame, rows y0..y1, columns x0..x1 (at most MAX_COLS wide).
grid_points: [MAX_COLS * 256][2]i32

point :: proc "contextless" (r: ^Range, x, y: i32) -> ([2]i32, bool) {
	if x < r.x0 || x > r.x1 || y < r.y0 || y > r.y1 { return {}, false }
	return grid_points[(y - r.y0) * MAX_COLS + (x - r.x0)], true
}

segment :: proc "contextless" (dc: win.HDC, a, b: [2]i32) {
	MoveToEx(dc, a.x, a.y, nil)
	LineTo(dc, b.x, b.y)
}

draw_lattice :: proc "contextless" (dc: win.HDC, r: ^Range) {
	fine := win.CreatePen(win.PS_SOLID, 1, win.RGB(70, 170, 200))
	terrain := win.CreatePen(win.PS_SOLID, 1, win.RGB(255, 230, 60))
	old := win.SelectObject(dc, win.HGDIOBJ(fine))
	// Every fine edge first, then the terrain triangle edges (every other row and column) on top.
	for pass in 0 ..< 2 {
		if pass == 1 { win.SelectObject(dc, win.HGDIOBJ(terrain)) }
		for y in r.y0 ..= r.y1 {
			if pass == 1 && y & 1 != 0 { continue }
			for x in r.x0 ..= r.x1 {
				// Terrain vertex (c, r) is fine cell (2c + (r & 1), 2r): every second cell of
				// every even row, shifted one cell on odd vertex rows.
				if pass == 1 && (x - ((y >> 1) & 1)) & 1 != 0 { continue }
				a, _ := point(r, x, y)
				step := i32(1 + pass)
				if b, ok := point(r, x + step, y); ok { segment(dc, a, b) }
				// down-left and down-right neighbours, one fine row (or one vertex row) down
				lx, rx := below(x, y)
				if pass == 0 {
					if b, ok := point(r, lx, y + 1); ok { segment(dc, a, b) }
					if b, ok := point(r, rx, y + 1); ok { segment(dc, a, b) }
				} else {
					if b, ok := point(r, x - 1, y + 2); ok { segment(dc, a, b) }
					if b, ok := point(r, x + 1, y + 2); ok { segment(dc, a, b) }
				}
			}
		}
	}
	win.SelectObject(dc, old)
	win.DeleteObject(win.HGDIOBJ(fine))
	win.DeleteObject(win.HGDIOBJ(terrain))
}

// Hexagon cells: the six corners round a cell are the centroids of the six lattice triangles
// that meet at it, so the hexagons tile the plane exactly (the dual of the triangle lattice).
hex_corners :: proc "contextless" (r: ^Range, x, y: i32) -> (corners: [6][2]i32, ok: bool) {
	c := point(r, x, y) or_return
	// neighbours in order: right, down-right, down-left, left, up-left, up-right; the row above
	// has the same half-cell shift as the row below
	dl, dr := below(x, y)
	n: [6][2]i32
	n[0] = point(r, x + 1, y) or_return
	n[1] = point(r, dr, y + 1) or_return
	n[2] = point(r, dl, y + 1) or_return
	n[3] = point(r, x - 1, y) or_return
	n[4] = point(r, dl, y - 1) or_return
	n[5] = point(r, dr, y - 1) or_return
	for i in 0 ..< 6 {
		a := n[i]; b := n[(i + 1) % 6]
		corners[i] = {(c.x + a.x + b.x) / 3, (c.y + a.y + b.y) / 3}
	}
	return corners, true
}

outline :: proc "contextless" (dc: win.HDC, corners: [6][2]i32) {
	for i in 0 ..< 6 { segment(dc, corners[i], corners[(i + 1) % 6]) }
}

draw_hexagons :: proc "contextless" (dc: win.HDC, r: ^Range) {
	pen := win.CreatePen(win.PS_SOLID, 1, win.RGB(255, 255, 255))
	old := win.SelectObject(dc, win.HGDIOBJ(pen))
	for y in r.y0 ..= r.y1 {
		for x in r.x0 ..= r.x1 {
			if corners, ok := hex_corners(r, x, y); ok { outline(dc, corners) }
		}
	}
	win.SelectObject(dc, old)
	win.DeleteObject(win.HGDIOBJ(pen))
}

// The map's per-cell ground flags, the game's own record of what stands where: layer +0x78 of
// the map object, mirrored at MAP_FLAGS. Bit 0 is set on every cell a landscape object or house
// covers (its BaseArea), bit 2 on its whole ExtendedArea, bit 1 on land.
FLAG_OCCUPIED :: 1
FLAG_EXTENDED :: 4

Dib :: struct {
	dc:     win.HDC,
	bitmap: win.HBITMAP,
	bits:   [^]u32,
	w, h:   i32,
}

frame_dib, mask_dib: Dib

make_dib :: proc "contextless" (reference: win.HDC, d: ^Dib, w, h: i32) -> bool {
	if d.dc != nil && d.w == w && d.h == h { return true }
	if d.dc != nil {
		win.DeleteDC(d.dc)
		win.DeleteObject(win.HGDIOBJ(d.bitmap))
		d^ = {}
	}
	info := win.BITMAPINFO{bmiHeader = {
		biSize = size_of(win.BITMAPINFOHEADER), biWidth = w, biHeight = -h,
		biPlanes = 1, biBitCount = 32, biCompression = win.BI_RGB,
	}}
	bits: rawptr
	d.dc = win.CreateCompatibleDC(reference)
	d.bitmap = win.CreateDIBSection(d.dc, &info, win.DIB_RGB_COLORS, &bits, nil, 0)
	if d.bitmap == nil { win.DeleteDC(d.dc); d^ = {}; return false }
	win.SelectObject(d.dc, win.HGDIOBJ(d.bitmap))
	d.bits = ([^]u32)(bits)
	d.w = w; d.h = h
	return true
}

// Occupied cells filled red, the rest of each extended area yellow, both at half strength over
// the frame, with darker outlines so neighbouring buildings' cells stay countable.
draw_ground_flags :: proc "contextless" (dc: win.HDC, r: ^Range, v: ^View) {
	flags := peek([^]u8, MAP_FLAGS)
	if flags == nil { return }
	if !make_dib(dc, &frame_dib, v.width, v.height) || !make_dib(dc, &mask_dib, v.width, v.height) { return }
	pixels := int(v.width * v.height)
	win.BitBlt(frame_dib.dc, 0, 0, v.width, v.height, dc, 0, 0, win.SRCCOPY)
	for i in 0 ..< pixels { mask_dib.bits[i] = 0 }
	marks := peek([^]u16, MAP_MARKS)
	is_door :: proc "contextless" (marks: [^]u16, index: i32) -> bool {
		return marks != nil && marks[index] & 0xe000 == 0x8000
	}
	red := win.CreateSolidBrush(win.RGB(255, 40, 40))
	yellow := win.CreateSolidBrush(win.RGB(255, 220, 40))
	green := win.CreateSolidBrush(win.RGB(40, 255, 80))
	old_brush := win.SelectObject(mask_dib.dc, win.HGDIOBJ(red))
	old_pen := win.SelectObject(mask_dib.dc, win.GetStockObject(NULL_PEN))
	for y in r.y0 ..= r.y1 {
		for x in r.x0 ..= r.x1 {
			f := flags[y * v.map_w + x]
			door := is_door(marks, y * v.map_w + x)
			if f & (FLAG_OCCUPIED | FLAG_EXTENDED) == 0 && !door { continue }
			corners, ok := hex_corners(r, x, y)
			if !ok { continue }
			brush := green if door else red if f & FLAG_OCCUPIED != 0 else yellow
			win.SelectObject(mask_dib.dc, win.HGDIOBJ(brush))
			Polygon(mask_dib.dc, &corners[0], 6)
		}
	}
	win.SelectObject(mask_dib.dc, old_brush)
	win.SelectObject(mask_dib.dc, old_pen)
	win.DeleteObject(win.HGDIOBJ(red))
	win.DeleteObject(win.HGDIOBJ(yellow))
	win.DeleteObject(win.HGDIOBJ(green))
	GdiFlush()
	for i in 0 ..< pixels {
		m := mask_dib.bits[i]
		if m != 0 { frame_dib.bits[i] = ((frame_dib.bits[i] >> 1) & 0x7f7f7f) + ((m >> 1) & 0x7f7f7f) }
	}
	win.BitBlt(dc, 0, 0, v.width, v.height, frame_dib.dc, 0, 0, win.SRCCOPY)

	occupied_pen := win.CreatePen(win.PS_SOLID, 1, win.RGB(150, 0, 0))
	extended_pen := win.CreatePen(win.PS_SOLID, 1, win.RGB(150, 120, 0))
	door_pen := win.CreatePen(win.PS_SOLID, 2, win.RGB(120, 255, 140))
	old := win.SelectObject(dc, win.HGDIOBJ(extended_pen))
	// Extended, then occupied, then doors on top with a heavier outline.
	for pass in 0 ..< 3 {
		if pass == 1 { win.SelectObject(dc, win.HGDIOBJ(occupied_pen)) }
		if pass == 2 { win.SelectObject(dc, win.HGDIOBJ(door_pen)) }
		for y in r.y0 ..= r.y1 {
			for x in r.x0 ..= r.x1 {
				f := flags[y * v.map_w + x]
				switch pass {
				case 0: if f & FLAG_OCCUPIED != 0 || f & FLAG_EXTENDED == 0 { continue }
				case 1: if f & FLAG_OCCUPIED == 0 { continue }
				case 2: if !is_door(marks, y * v.map_w + x) { continue }
				}
				if corners, ok := hex_corners(r, x, y); ok { outline(dc, corners) }
			}
		}
	}
	win.SelectObject(dc, old)
	win.DeleteObject(win.HGDIOBJ(occupied_pen))
	win.DeleteObject(win.HGDIOBJ(extended_pen))
	win.DeleteObject(win.HGDIOBJ(door_pen))
}

mode := 3
previous_g, previous_s: bool
dump_index := 0
dll_dir: [520]u16
dll_dir_len := 0

key_pressed :: proc "contextless" (vk: i32, previous: ^bool) -> bool {
	down := win.GetAsyncKeyState(vk) < 0
	pressed := down && !previous^
	previous^ = down
	return pressed
}

text :: proc(dc: win.HDC, x, y: i32, format: string, args: ..any) {
	buffer: [256]u8
	s := fmt.bprintf(buffer[:], format, ..args)
	win.SetTextColor(dc, win.RGB(0, 0, 0))
	TextOutA(dc, x + 1, y + 1, raw_data(s), i32(len(s)))
	win.SetTextColor(dc, win.RGB(255, 255, 160))
	TextOutA(dc, x, y, raw_data(s), i32(len(s)))
}

output_path :: proc(name: string) -> cstring16 {
	@(static) path: [600]u16
	n := copy(path[:], dll_dir[:dll_dir_len])
	for c in name { path[n] = u16(c); n += 1 }
	path[n] = 0
	return cstring16(raw_data(path[:]))
}

append_log :: proc(line: string) {
	file := win.CreateFileW(output_path("grid_overlay.log"), win.FILE_APPEND_DATA, win.FILE_SHARE_READ, nil, win.OPEN_ALWAYS, 0, nil)
	if file == win.INVALID_HANDLE_VALUE { return }
	written: win.DWORD
	win.WriteFile(file, raw_data(line), win.DWORD(len(line)), &written, nil)
	win.CloseHandle(file)
}

save_bmp :: proc(source: win.HDC, width, height: i32, name: string) {
	info := win.BITMAPINFO{bmiHeader = {
		biSize = size_of(win.BITMAPINFOHEADER), biWidth = width, biHeight = -height,
		biPlanes = 1, biBitCount = 24, biCompression = win.BI_RGB,
	}}
	bits: rawptr
	memory := win.CreateCompatibleDC(source)
	bitmap := win.CreateDIBSection(memory, &info, win.DIB_RGB_COLORS, &bits, nil, 0)
	if bitmap == nil { win.DeleteDC(memory); return }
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
}

nearest_cell :: proc "contextless" (r: ^Range, mx, my: i32) -> (cx, cy: i32, found: bool) {
	best := i32(max(i32))
	for y in r.y0 ..= r.y1 {
		for x in r.x0 ..= r.x1 {
			p, _ := point(r, x, y)
			d := (p.x - mx) * (p.x - mx) + (p.y - my) * (p.y - my)
			if d < best { best = d; cx = x; cy = y; found = true }
		}
	}
	return
}

MODE_COUNT :: 4
MODE_NAMES := [MODE_COUNT]string{"off", "lattice", "hexagons", "ground flags"}
frame_counter := 0

// A request file next to the DLL, deleted once seen: lets a script drive the overlay while the
// game window has no keyboard focus.
take_request :: proc(name: string) -> bool {
	path := output_path(name)
	if win.GetFileAttributesW(path) == win.INVALID_FILE_ATTRIBUTES { return false }
	win.DeleteFileW(path)
	return true
}

overlay_frame :: proc "contextless" () {
	context = runtime.default_context()
	// Alt+key arrives as WM_SYSKEYDOWN, which the game ignores (it only takes F10 that way).
	alt := win.GetAsyncKeyState(win.VK_MENU) < 0
	if key_pressed('G', &previous_g) && alt { mode = (mode + 1) % MODE_COUNT }
	dump := key_pressed('S', &previous_s) && alt
	frame_counter += 1
	if frame_counter % 15 == 0 {
		if take_request("grid_dump.request") { dump = true }
		names := [MODE_COUNT]string{"grid_mode0.request", "grid_mode1.request", "grid_mode2.request", "grid_mode3.request"}
		for name, i in names { if take_request(name) { mode = i } }
	}
	if mode == 0 && !dump { return }
	v, ok := read_view()
	if !ok { return }
	display := peek(uintptr, peek(uintptr, APP_DISPLAY) + 0xc)
	if display == 0 { return }
	surface := peek(uintptr, display + 0x1c)
	if surface == 0 { return }
	vtable := peek([^]rawptr, surface)
	get_dc := cast(proc "stdcall" (surface: uintptr, dc: ^win.HDC) -> i32)vtable[0x44 / 4]
	release_dc := cast(proc "stdcall" (surface: uintptr, dc: win.HDC) -> i32)vtable[0x68 / 4]
	dc: win.HDC
	if get_dc(surface, &dc) != 0 { return }
	defer release_dc(surface, dc)

	r := visible_range(&v)
	if r.x1 - r.x0 + 1 > MAX_COLS { r.x1 = r.x0 + MAX_COLS - 1 }
	if r.y1 - r.y0 + 1 > len(grid_points) / MAX_COLS { r.y1 = r.y0 + i32(len(grid_points) / MAX_COLS) - 1 }
	for y in r.y0 ..= r.y1 {
		for x in r.x0 ..= r.x1 { grid_points[(y - r.y0) * MAX_COLS + (x - r.x0)] = cell_screen(&v, x, y) }
	}

	if dump {
		buffer: [32]u8
		save_bmp(dc, v.width, v.height, fmt.bprintf(buffer[:], "original-frame-%03d.bmp", dump_index))
	}
	SetBkMode(dc, 1) // transparent text
	switch mode {
	case 1: draw_lattice(dc, &r)
	case 2: draw_hexagons(dc, &r)
	case 3: draw_ground_flags(dc, &r, &v)
	}
	mouse := peek(uintptr, MOUSE)
	mx := peek(i32, mouse + 0x10)
	my := peek(i32, mouse + 0x14)
	cx, cy, found := nearest_cell(&r, mx, my)
	cell_flags := peek([^]u8, MAP_FLAGS)[cy * v.map_w + cx] if found && peek(uintptr, MAP_FLAGS) != 0 else 0
	text(dc, 60, v.height - 18, "%s  view %.0f/%.0f/%.1f  camera %d,%d  cell %d,%d flags %02x  Alt+G mode  Alt+S save",
		MODE_NAMES[mode], v.y_float, v.x_float, v.e_float, v.camera_x, v.camera_y, cx, cy, cell_flags)
	if mode == 3 {
		text(dc, 60, v.height - 34, "red: occupied (flag bit 0)   yellow: rest of the extended area (bit 2)   green: doors")
	}
	if dump {
		buffer: [32]u8
		save_bmp(dc, v.width, v.height, fmt.bprintf(buffer[:], "original-grid-%03d.bmp", dump_index))
		log: [2048]u8
		n := len(fmt.bprintf(log[:], "dump %03d: view y %.3f x %.3f e %.3f fixed %d/%d/%d half %d zoom %d camera %d,%d frame %dx%d origin %d,%d map %dx%d mouse %d,%d nearest %d,%d\n",
			dump_index, v.y_float, v.x_float, v.e_float, v.y_step, v.x_step, v.elevation, v.half, v.zoom,
			v.camera_x, v.camera_y, v.width, v.height, v.origin_x, v.origin_y, v.map_w, v.map_h, mx, my, cx, cy))
		// The answer to the grid question: screen positions of a cell, its right neighbour and the
		// two cells below it, on an even and an odd row near the frame centre.
		ex, ey, _ := nearest_cell(&r, v.width / 2, v.height / 2)
		ey &~= 1
		for row in 0 ..< 2 {
			y := ey + i32(row)
			a, _ := point(&r, ex, y); b, _ := point(&r, ex + 1, y)
			dl, dr := below(ex, y)
			c, _ := point(&r, dl, y + 1); d, _ := point(&r, dr, y + 1)
			n += len(fmt.bprintf(log[n:], "  cell %d,%d (h %d) at %v; %d,%d at %v; below %d,%d at %v and %d,%d at %v\n",
				ex, y, elevation_at(ex, y), a, ex + 1, y, b, dl, y + 1, c, dr, y + 1, d))
		}
		append_log(string(log[:n]))
		dump_index += 1
	}
}

overlay_entry :: proc "c" () {
	overlay_frame()
}

// The call at HOOK_CALL is thiscall (ecx = app, three stack arguments, callee pops 12). Odin's
// "fastcall" on i386 does not take ecx/edx in registers, so the replacement is a machine-code
// thunk: re-push the three arguments, call UPLOAD with ecx untouched, keep its eax, run the
// overlay, return popping 12 bytes.
make_thunk :: proc "contextless" () -> rawptr {
	code := ([^]u8)(win.VirtualAlloc(nil, 64, win.MEM_COMMIT | win.MEM_RESERVE, win.PAGE_EXECUTE_READWRITE))
	if code == nil { return nil }
	bytes := [?]u8{
		0xff, 0x74, 0x24, 0x0c, // push dword [esp+12]  (y)
		0xff, 0x74, 0x24, 0x0c, // push dword [esp+12]  (x)
		0xff, 0x74, 0x24, 0x0c, // push dword [esp+12]  (bitmap)
		0xb8, 0, 0, 0, 0,       // mov eax, UPLOAD
		0xff, 0xd0,             // call eax
		0x50,                   // push eax
		0xb8, 0, 0, 0, 0,       // mov eax, overlay_entry
		0xff, 0xd0,             // call eax
		0x58,                   // pop eax
		0xc2, 0x0c, 0x00,       // ret 12
	}
	upload := u32(UPLOAD)
	entry := u32(uintptr(rawptr(overlay_entry)))
	for i in 0 ..< 4 {
		bytes[13 + i] = u8(upload >> (8 * uint(i)))
		bytes[21 + i] = u8(entry >> (8 * uint(i)))
	}
	for b, i in bytes { code[i] = b }
	return code
}

// The hook site already calls a thunk made by make_thunk: same three pushes and mov eax, UPLOAD.
previous_thunk :: proc "contextless" (site: [^]u8) -> (rawptr, bool) {
	if site[0] != 0xe8 { return nil, false }
	target := uintptr(HOOK_CALL + 5) + uintptr((^i32)(rawptr(uintptr(HOOK_CALL + 1)))^)
	if target == UPLOAD { return nil, false }
	// The 32-bit MEMORY_BASIC_INFORMATION: core:sys/windows declares the 64-bit layout (with
	// PartitionId), which puts State 4 bytes late on windows_i386.
	Memory_Info :: struct {
		base, allocation_base: rawptr,
		allocation_protect:    u32,
		region_size:           uint,
		state, protect, type:  u32,
	}
	info: Memory_Info
	if win.VirtualQuery(rawptr(target), (^win.MEMORY_BASIC_INFORMATION)(&info), size_of(info)) == 0 || info.state != win.MEM_COMMIT { return nil, false }
	code := ([^]u8)(rawptr(target))
	prefix := [?]u8{0xff, 0x74, 0x24, 0x0c, 0xff, 0x74, 0x24, 0x0c, 0xff, 0x74, 0x24, 0x0c, 0xb8}
	for b, i in prefix { if code[i] != b { return nil, false } }
	if (^u32)(rawptr(target + 13))^ != u32(UPLOAD) { return nil, false }
	return rawptr(target), true
}

@(init)
install :: proc "contextless" () {
	module: win.HMODULE
	GetModuleHandleExW(4 | 2, rawptr(install), &module) // FROM_ADDRESS | UNCHANGED_REFCOUNT
	n := win.GetModuleFileNameW(module, raw_data(dll_dir[:]), u32(len(dll_dir)))
	for n > 0 && dll_dir[n - 1] != '\\' && dll_dir[n - 1] != '/' { n -= 1 }
	dll_dir_len = int(n)

	site := ([^]u8)(rawptr(uintptr(HOOK_CALL)))
	// A newer build loaded into a game that already runs an older overlay takes over that
	// overlay's thunk (RWX memory) by pointing its second call here; the game keeps running.
	if previous, ok := previous_thunk(site); ok {
		(^u32)(rawptr(uintptr(previous) + 21))^ = u32(uintptr(rawptr(overlay_entry)))
		FlushInstructionCache(win.GetCurrentProcess(), previous, 32)
		win.OutputDebugStringA("grid_overlay: took over the running overlay's hook")
		return
	}
	expected := HOOK_BYTES
	for i in 0 ..< 5 {
		if site[i] != expected[i] {
			win.OutputDebugStringA("grid_overlay: unexpected code at the hook site, not hooking")
			return
		}
	}
	thunk := make_thunk()
	if thunk == nil { return }
	old: win.DWORD
	win.VirtualProtect(site, 5, win.PAGE_EXECUTE_READWRITE, &old)
	(^i32)(rawptr(uintptr(HOOK_CALL + 1)))^ = i32(uintptr(thunk)) - i32(HOOK_CALL + 5)
	win.VirtualProtect(site, 5, old, &old)
	FlushInstructionCache(win.GetCurrentProcess(), site, 5)
	win.OutputDebugStringA("grid_overlay: hooked the frame upload")
}
