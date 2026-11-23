# Native desktop build and run

The engine is Odin with Odin's bundled `vendor:raylib` bindings and native
libraries. Rust, Python, Cargo, CMake, a system raylib installation, and a game
asset extraction step are **not** build or runtime dependencies. All commands
below run from the repository root; no source edits or machine-specific paths
are required.

The CI matrix pins the official Odin `dev-2026-11a` toolchain for reproducible
builds. A compatible current Odin development release may also be used.

## Windows

Install Odin with Scoop (or use the official Windows zip and add its extracted
directory to `PATH`):

```powershell
scoop install odin
odin version
```

A Microsoft C/C++ toolchain is required if the selected Odin distribution does
not provide its linker. Install Visual Studio Build Tools with the Desktop C++
workload using its normal installer. Then run in PowerShell:

```powershell
New-Item -ItemType Directory -Force bin
odin test src/cultures
odin build src -collection:traditions=src -out:bin/traditions.exe
./bin/traditions.exe --game "C:\Games\Cultures"
```

The quoted `--game` value is only an example. Point it to your legally obtained
installation; the engine never substitutes this example or another local path.

## Linux

Odin needs Clang and raylib's X11 development libraries. On Ubuntu/Debian:

```sh
sudo apt-get update
sudo apt-get install clang libx11-dev libxcursor-dev libxrandr-dev libxinerama-dev libxi-dev
```

Download and extract the official `odin-linux-amd64-dev-2026-11a.tar.gz` from
<https://github.com/odin-lang/Odin/releases/tag/dev-2026-11a> and add the
extracted directory to `PATH`, or use your distribution's equivalent current
Odin package. Then:

```sh
mkdir -p bin
odin test src/cultures
odin build src -collection:traditions=src -out:bin/traditions
./bin/traditions --game "/home/you/Games/Cultures"
```

Other Linux architectures can use the corresponding official Odin archive.
The raylib application requires a graphical desktop session; corpus checks do
not.

## macOS

On Apple silicon, install the Xcode command-line tools and the official Odin
macOS archive:

```sh
xcode-select --install
# Extract odin-macos-arm64-dev-2026-11a.tar.gz and add its directory to PATH.
```

Then run:

```sh
mkdir -p bin
odin test src/cultures
odin build src -collection:traditions=src -out:bin/traditions
./bin/traditions --game "/Users/you/Games/Cultures"
```

The pinned official download targets Apple silicon. Older Intel installations
need an Odin toolchain built for that host; the engine source and commands do
not otherwise change.

## Headless installed-corpus validation

`--check` validates all supported archive formats without opening a window or
requiring a display server:

```sh
# Windows
./bin/traditions.exe --game "C:\Games\Cultures" --check
# Linux or macOS
./bin/traditions --game "/path/to/Cultures" --check
```

A valid installation contains `data_l/data.lib`, `data_l/data_m.lib`, and
`data_l/data_v.lib`. An absent `--game`, a missing directory, or incomplete
archives produces an actionable diagnostic and a nonzero exit code. Invalid
startup checks are part of CI and do not require proprietary data.

## Verification and generated files

`.github/workflows/odin.yml` builds and tests on Windows, Ubuntu, and macOS and
checks invalid-startup behavior on all three. Native Windows and Ubuntu/WSL
builds and all 48 synthetic tests have also been run directly. No proprietary
installation is used by CI; local installed-corpus checks remain opt-in.

Executables, test binaries, captures, extracted original data, and corpus logs
belong in ignored `bin/` or `test-tmp/` locations. Do not commit original game
assets or generated files.
