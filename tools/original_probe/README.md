# Original-game timing probe

Measures timings on the original Cultures.exe itself, where the disassembly leaves them open.
It logs the game's own clock, creatures, animations, AI and houses on every world step. Two
32-bit Odin programs:

| File | What it does |
| --- | --- |
| `inject.odin` | Starts `Cultures.exe` from the install (or opens a running one with `--pid`), waits for its window and loads the DLL with `CreateRemoteThread(LoadLibraryA)`. Nothing in the install changes. Adapted from `tools/original_grid`. |
| `probe/` | The DLL. It hooks the world step (`0x41b1ca`, `call 0x41b518`) and the per-frame upload (`0x4524f2`), redirects `GetCursorPos` so the game sees a virtual cursor, and reads the creature, human, house and animation pools at the addresses listed at the top of `probe.odin`. |

```sh
odin build tools/original_probe/inject.odin -file -target:windows_i386 -out:test-tmp/probe_inject.exe
odin build tools/original_probe/probe -target:windows_i386 -build-mode:dll -out:test-tmp/probe.dll
test-tmp/probe_inject.exe --game "D:/GOG Games/Cultures" --dll test-tmp/probe.dll
```

It needs no keyboard focus and never moves the real cursor. Write one command a line to
`probe.request` next to the DLL; the DLL runs it and deletes the file. Answers go to
`probe_out.txt`, and `probe_status.txt` is rewritten twice a second (screen, world step,
logging).

| Command | Effect |
| --- | --- |
| `click X Y`, `rclick X Y`, `move X Y`, `key VK`, `wait MS` | Queue virtual input in 800x600 game coordinates (menus and map) |
| `log start NAME` / `log stop` | Write `NAME_ticks.csv` (step, timeGetTime, QPC, game speed), `NAME_creatures.csv` (cell, step progress and speed, animation and frame, job command and countdown, carried good, and the needs and family columns below), `NAME_houses.csv` (stock rows in tenths, crockery/furniture/oil wear, family count) and the other logs |
| `watch all [PLAYER]`, `watch I J ...` | Which creatures the creature log covers |
| `setstock HOUSE ROW TENTHS` | Set a house's stock row |
| `speed N` | Game steps per 83 ms tick (1 = normal) |
| `peek ADDR [N]`, `poke ADDR SIZE VALUE`, `dump WHAT` | Read or write game memory |
| `pokep IDX OFF SIZE VALUE` | Write creature IDX's person block + OFF (decimal; a negative OFF reaches the human record, -368 = its start) |
| `pokeh HOUSE OFF SIZE VALUE` | Write house HOUSE + OFF |

Needs and family columns of the creature log: `food` (person+0x126), `sleep` (+0x128), `life` (+0x12a),
`conv` and `relig` (+0x130, +0x131), `freeze` (+0x124), `failed` (+0x100, the last failed task),
`order` (+0x11c, 53 = none), `gear` (+0x138 bits: 1 wooden tool, 2 iron tool, 4 shoes, 8 beer),
`beer` (+0x13e), and from the human record (person-0x170): `home` (+4), `work` (+6), `spouse` (+0xc),
`link` (+0xe, mother/child), `wants` (+0x20, wants to marry), `birth` (+0x22, birth order) and
`chars` (+0x25..+0x29 as hex: strength, stamina, rhetoric, piety, unspent points). The house log adds
`crockery6a`, `furniture6b`, `oil6c` and `families4c`.
| `shot NAME` | Save the frame as `NAME.bmp` |
| `mark TEXT` | Note a line in the marks log |

First result (Ice Age, f_009): the world step is 83.00 ms. Animation frames advance one per
step. The mill turns grain into flour in 52 steps. A walker crosses a cell in
ceil(256 / WalkSpeed) steps. Taking a good out of a house takes 3 steps and putting one in
5. See `docs/PRODUCTION.md`.

The addresses are for the GOG build that reports "Cultures - Build 227". The DLL checks the
bytes at its hook sites and leaves any other build alone. Keep the logs and captures in
`test-tmp` (git-ignored): they come from the original game. See `tools/original_grid/README.md` for the
32-bit Odin pitfalls.
