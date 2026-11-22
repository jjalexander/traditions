# Traditions — an Odin-native Cultures recreation

Traditions is intended as a Julius-style engine for Cultures (2000): the game
logic and presentation are implemented in Odin, while a legally obtained
original installation supplies proprietary data at runtime. No original assets
are bundled.

```sh
mkdir -p bin
odin build src -collection:traditions=src -out:bin/traditions.exe
odin test src/cultures
./bin/traditions.exe --game "D:/GOG Games/Cultures" --check
```

See `docs/ODIN_FOUNDATION.md` for architecture and diagnostics. This is an
early foundation, not yet a playable recreation.

# Project Documentation

## Work History

- Some work has been done in the following locations:
  - `C:\Users\jj\.t3\worktrees\survival-test\t3-bafc193b`
  - `H:\Rust Projects\survival-test`

These directories contain previous Rust code and related files that were part of earlier development efforts.
