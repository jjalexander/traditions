# Odin engine foundation

`src/` is the native Odin implementation. The former Rust workspace and Python
scripts in this repository are development references only; neither is invoked
by the Odin build or executable.

## Build and test

```sh
mkdir -p bin
odin build src -collection:traditions=src -out:bin/traditions.exe
odin test src/cultures
```

The normal game requires an original Cultures (2000) installation. Select it
explicitly; there is no machine-specific default and no bundled replacement
asset set:

```sh
./bin/traditions.exe --game "D:/GOG Games/Cultures"
./bin/traditions.exe --game "D:/GOG Games/Cultures" --check
```

The initial entry point verifies that the installation directory, `data_l`, and
all three required archives exist, then parses every archive before reporting
success. The optional `--check` mode additionally parses every CIF entry in
all three archives and reports file/line totals. Running without `--game`,
with a nonexistent path, or with missing archives produces a diagnostic and
nonzero exit status. Later engine work will
use the same validated installation object rather than introducing a fallback
proprietary-data source.

## Implementation boundaries

- `src/cultures/archive.odin` reads version-1 `.lib` indexes in place. Entry
  lookup treats slash direction and ASCII case as equivalent while retaining
  original entry-name bytes. Payloads must begin after the directory and fit
  inside the archive.
- `src/cultures/cif.odin` decrypts the independent index and text blocks and
  validates the known header, both line counts, strictly increasing offsets,
  line kinds, NUL termination, and exact file consumption. Text remains byte
  data; unknown higher-level field semantics are not guessed.
- `src/cultures/installation.odin` owns validated paths without consulting a
  hard-coded installation location.
- `src/main.odin` is the installation-dependent executable entry point.
- Synthetic `.rs`-independent Odin tests construct all archive/CIF fixtures in
  memory or temporary directories. They never read Cultures files.

The reference evidence in `claudedocs/` and the GUI/format documents remains
useful for implementing later PCX/BMD/FNT/CDF/map readers. A format is only
listed as supported after its native reader has strict synthetic tests and an
optional installed-corpus check. Unknown bytes and fields remain preserved.

No proprietary archive contents, images, audio, maps, or extracted files are
copied into this repository or into `bin/`.
