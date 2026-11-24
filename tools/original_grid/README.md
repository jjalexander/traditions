# Original-game grid overlay

Draws the original Cultures.exe's own map grid over its in-game frames, so our grid can be
checked against the game itself. Two 32-bit Odin programs:

| File | What it does |
| --- | --- |
| `inject.odin` | Starts `Cultures.exe` from the install (or opens a running one with `--pid`), waits for its window and loads the DLL with `CreateRemoteThread(LoadLibraryA)`. Nothing in the install changes. |
| `overlay/` | The DLL. It redirects the in-game tick's per-frame upload call (`0x4524f2`, `call 0x463381`) to a small thunk that runs the upload, then draws on the back buffer through `IDirectDrawSurface7::GetDC`. Points use the game's transform (`0x40be15` + `0x408b6d`) re-implemented with the view's live parameters, and the game's own height function (see `CULTURES_HOUSE_FORMAT.md`, "The original's grid"). |

```sh
odin build tools/original_grid/inject.odin -file -target:windows_i386 -out:test-tmp/grid_inject.exe
odin build tools/original_grid/overlay -target:windows_i386 -build-mode:dll -out:test-tmp/grid_overlay.dll
test-tmp/grid_inject.exe --game "D:/GOG Games/Cultures" --dll test-tmp/grid_overlay.dll
```

Both must target `windows_i386`, because the game is PE32. Load a mission and the grid appears.
In game:

- **Alt+G** cycles through off, the triangle lattice (cyan fine cells, yellow terrain
  triangles), the hexagon cells (the dual of the lattice: each corner is the centroid of a
  lattice triangle), and the ground flags (the default): every cell the game marks occupied
  filled red, and the rest of every extended area filled yellow. The flags are the game's own
  per-cell layer (map object `+0x78`, mirrored at `0x4bd044`): bit 0 = occupied (BaseArea),
  bit 2 = ExtendedArea, bit 1 = land. Doors are green, from layer `+0x68` (mirrored at
  `0x4bd034`), where house n writes `0x8000|n` on its door cell.
- **Alt+S** saves `original-frame-NNN.bmp` (without the grid) and `original-grid-NNN.bmp` (with
  it) next to the DLL. It also appends the live projection, the camera and the screen positions
  of a cell, its right neighbour and the two cells below it, on an even and an odd row, to
  `grid_overlay.log`.

A script can drive it without keyboard focus: creating `grid_dump.request` next to the DLL saves
a frame, and `grid_mode0.request` ... `grid_mode3.request` pick a mode; the DLL deletes the file
once it has acted. The game draws no frames while minimised.

A newer build can be loaded into a game that already runs an older one: give the DLL a new
file name (Windows returns the loaded module for a path it has seen) and inject it with
`--pid`; it re-points the running hook's thunk at itself, so the game keeps running.

F8 and F9 are the game's own hotkeys; Alt+key reaches the game as `WM_SYSKEYDOWN`, which it ignores.
The status line shows the projection, the camera and the cell whose projected point is nearest
the cursor (nearest point, not the game's own picker).

The addresses are for the GOG build that reports "Cultures - Build 227" (built 2001-06-21). The
DLL checks the five bytes at the hook site and leaves any other build alone. Keep the
captures in `test-tmp` (git-ignored): they are images of the original game.

Notes for 32-bit Odin: `core:path/filepath` faults on `windows_i386`, and so does returning from
`main` (the injector calls `ExitProcess`). `core:sys/windows`'s `MEMORY_BASIC_INFORMATION` has the
64-bit layout, so the DLL declares the 32-bit one itself. `proc "fastcall"` does not take `ecx`/`edx` in
registers, which is why the hook is a machine-code thunk rather than an Odin procedure.
