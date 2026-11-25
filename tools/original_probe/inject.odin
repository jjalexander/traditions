// inject starts the original Cultures.exe from a legal install and loads the timing probe DLL
// into it, or loads the DLL into an already running game (--pid). Nothing in the install is
// changed: the DLL is loaded with CreateRemoteThread(LoadLibraryA) once the game's window exists.
// Adapted from tools/original_grid/inject.odin.
//
// Both programs must be 32-bit, like the game, so LoadLibraryA has the same address here as in
// the game:
//
//   odin build tools/original_probe/inject.odin -file -target:windows_i386 -out:test-tmp/probe_inject.exe
//   odin build tools/original_probe/probe -target:windows_i386 -build-mode:dll -out:test-tmp/probe.dll
//   test-tmp/probe_inject.exe --game "D:/GOG Games/Cultures" --dll test-tmp/probe.dll
package main

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"
import win "core:sys/windows"

Found_Window :: struct {
	pid:  win.DWORD,
	hwnd: win.HWND,
}

find_window :: proc "system" (hwnd: win.HWND, param: win.LPARAM) -> win.BOOL {
	found := (^Found_Window)(uintptr(param))
	pid: win.DWORD
	win.GetWindowThreadProcessId(hwnd, &pid)
	if pid == found.pid && win.IsWindowVisible(hwnd) {
		found.hwnd = hwnd
		return false
	}
	return true
}

wait_for_window :: proc(pid: win.DWORD, seconds: int) -> bool {
	found := Found_Window{pid = pid}
	for _ in 0 ..< seconds * 10 {
		win.EnumWindows(find_window, win.LPARAM(uintptr(&found)))
		if found.hwnd != nil { return true }
		win.Sleep(100)
	}
	return false
}

inject :: proc(process: win.HANDLE, dll_path: string) -> bool {
	path := strings.clone_to_cstring(dll_path)
	size := uint(len(dll_path) + 1)
	remote := win.VirtualAllocEx(process, nil, size, win.MEM_COMMIT | win.MEM_RESERVE, win.PAGE_READWRITE)
	if remote == nil {
		fmt.eprintln("VirtualAllocEx failed:", win.GetLastError())
		return false
	}
	written: uint
	if !win.WriteProcessMemory(process, remote, rawptr(path), size, &written) {
		fmt.eprintln("WriteProcessMemory failed:", win.GetLastError())
		return false
	}
	kernel32 := win.GetModuleHandleW(win.L("kernel32.dll"))
	load_library := win.GetProcAddress(kernel32, "LoadLibraryA")
	thread := win.CreateRemoteThread(process, nil, 0, auto_cast load_library, remote, 0, nil)
	if thread == nil {
		fmt.eprintln("CreateRemoteThread failed:", win.GetLastError())
		return false
	}
	win.WaitForSingleObject(thread, 10_000)
	module: win.DWORD
	win.GetExitCodeThread(thread, &module)
	win.CloseHandle(thread)
	if module == 0 {
		fmt.eprintln("LoadLibraryA returned NULL in the game: wrong path or the DLL failed to load")
		return false
	}
	fmt.printfln("loaded %s at 0x%08x", dll_path, module)
	return true
}

main :: proc() {
	game_dir := "D:/GOG Games/Cultures"
	dll := "test-tmp/probe.dll"
	pid: win.DWORD
	args := os.args[1:]
	for i := 0; i < len(args); i += 1 {
		switch args[i] {
		case "--game": i += 1; game_dir = args[i]
		case "--dll": i += 1; dll = args[i]
		case "--pid":
			i += 1
			value, ok := strconv.parse_uint(args[i])
			if !ok { fmt.eprintln("bad --pid"); os.exit(2) }
			pid = win.DWORD(value)
		case:
			fmt.eprintln("usage: probe_inject [--game DIR] [--dll PATH] [--pid PID]")
			os.exit(2)
		}
	}
	// Win32 directly: core:path/filepath faults when built for windows_i386.
	full: [1024]u16
	length := win.GetFullPathNameW(win.utf8_to_wstring(dll), u32(len(full)), cstring16(raw_data(full[:])), nil)
	if length == 0 || win.GetFileAttributesW(cstring16(raw_data(full[:]))) == win.INVALID_FILE_ATTRIBUTES {
		fmt.eprintln("DLL not found:", dll)
		os.exit(1)
	}
	dll_abs, _ := win.utf16_to_utf8(full[:length])

	process: win.HANDLE
	if pid != 0 {
		process = win.OpenProcess(win.PROCESS_ALL_ACCESS, false, pid)
		if process == nil {
			fmt.eprintln("OpenProcess failed:", win.GetLastError())
			os.exit(1)
		}
	} else {
		exe := strings.concatenate({game_dir, "/Cultures.exe"})
		startup := win.STARTUPINFOW{cb = size_of(win.STARTUPINFOW)}
		info: win.PROCESS_INFORMATION
		command := win.utf8_to_wstring(strings.concatenate({"\"", exe, "\""}))
		if !win.CreateProcessW(
			win.utf8_to_wstring(exe), command, nil, nil, false, 0, nil,
			win.utf8_to_wstring(game_dir), &startup, &info,
		) {
			fmt.eprintln("CreateProcessW failed:", win.GetLastError())
			os.exit(1)
		}
		win.CloseHandle(info.hThread)
		process = info.hProcess
		pid = info.dwProcessId
		fmt.println("started Cultures.exe pid", pid)
		if !wait_for_window(pid, 60) {
			fmt.eprintln("no game window after 60 s")
			os.exit(1)
		}
	}
	if !inject(process, dll_abs) { os.exit(1) }
	win.CloseHandle(process)
	// ExitProcess rather than returning: the windows_i386 runtime faults on its way out.
	win.ExitProcess(0)
}
