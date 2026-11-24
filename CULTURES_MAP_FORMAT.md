# Cultures map format: verified subset

This records only behavior confirmed against the installed game. It is not yet a specification of map gameplay semantics. `src/cultures/map.odin` implements the container and compression described here, with synthetic tests and the optional full-installation `--check`.

## Scope

The installation has 56 `.map` entries: 45 in `data_m.lib` and 11 editor macro maps in `data_v.lib`.

- 51 maps use the version 11 or 12 chunked format below.
- All 457 compressed layers in those maps pass decoding, decoded-size and exact-stream-consumption checks.
- All 48 `nall` chunks parse to 1,445,703 landscape placements with valid name IDs and in-bounds coordinates.
- Five version 6 legacy editor macro maps (`berg.map`, `berg_ol.map`, `berg_or.map`, `berg_ul.map`, `berg_ur.map`) use another layout. They are deliberately skipped, not misdecoded; `--check` reports each one with its detected version.

## Header and chunk framing

Integer fields are little-endian.

| Offset | Type | Confirmed meaning |
|---:|---|---|
| 0 | `u16` | Format version; 11 and 12 are supported |
| 2 | `u16` | Map width |
| 4 | `u16` | Map depth |
| 6 onward | chunks | Four-byte tag, `u32` payload size, then exactly that many payload bytes |

Examples:

- `data_m/c1_01.map`: version 12, **260×200**
- `data_m/i_001.map`: version 12, **260×260**
- `data_m/s_001.map`: version 12, **100×120**
- `data_v/ve_edit/macromaps/test.map`: version 11, **20×20**

The map ends with `64 6e 65 00 00 00 00 00`: the tag `dne\0` and a zero `u32`. A `cesx` chunk is followed by unframed bytes before that terminator. The current parser preserves these as `footer` without interpreting them; observed footers include nonzero data. The framing and meaning of this footer require further analysis.

## Compressed layer header

A compressed chunk payload has this structure:

| Offset | Type/size | Confirmed meaning |
|---:|---|---|
| 0 | 5 bytes | `01 6b 63 70 58`, or `\x01kcpX` |
| 5 | 1 byte | ASCII `8` for one-byte values or `6` for two-byte values |
| 6 | 7 bytes | `65 6c 72 00 00 ee ee`, or `elr\0\0\xee\xee` |
| 13 | `u32` | Exact uncompressed byte count |
| 17 | `u32` | Total chunk payload size minus one |
| 21 onward | bytes | Run-length encoded values |

Two-byte values remain little-endian. The byte `6` is a format marker, not a claim that values are six bytes wide.

## Run-length encoding

Each control byte uses its low seven bits as a **value count**, not a byte count:

- High bit clear: copy that many literal values from the stream.
- High bit set: read one value and repeat it that many times.

A one-byte layer therefore consumes 1 or `count` bytes after the control for a repeat or literal respectively. A two-byte layer consumes 2 or `2 × count` bytes.

For example:

- `e4 01` in an X8 layer emits 100 copies of byte `01`.
- `83 7e 00` in an X6 layer emits three little-endian `u16` values of 126.
- `02 01 00 02 00` in an X6 layer emits the two literal values 1 and 2.

The decoder stops only at the declared uncompressed size and then requires exact consumption of the compressed stream. Runs that underfill, overfill, truncate, or leave unused bytes are errors. Zero-length literal controls occur in valid files and are accepted.

## Chunk inventory and decoded sizes

These formulas have been checked over all supported installed maps. The tag names are retained verbatim; assigning gameplay names such as height, terrain or object ownership would currently go beyond the evidence.

| Tag | Value width | Decoded byte size |
|---|---:|---:|
| `iehm` | 1 | `width × depth / 4` |
| `gilm` | 1 | `width × depth / 4` |
| `apem` | 2 | `width × depth / 2` |
| `bpem` | 2 | `width × depth / 2` |
| `sfgm` | 1 | `width × depth` |
| `rtsm` | 2 | `2 × width × depth` |
| `oibm` | 1 | `width × depth / 4` |
| `nocm` | 1 | `width × depth / 4` (present in version 11 `test.map`) |
| `2ocm` | 1 | `width × depth` |
| `pxem` | 2 | `width × depth / 2` |

`tocx` and `cesx` are preserved as raw payloads. They contain structured numeric data, but their complete layouts and semantics remain unverified.

## Landscape names and placements (`nall`)

The complete `nall` payload layout is confirmed:

1. `u32 name_count`.
2. For each name: `u8 byte_length`, exactly that many Latin-1 string bytes, then a zero terminator. The length excludes the terminator.
3. `u32 placement_count`.
4. For each placement: three little-endian `u16` fields—`x`, `y`, and zero-based `name_id`.

A placement therefore occupies six bytes. The declared placement count must consume the payload exactly, every ID must refer to a name, and every coordinate must be inside the dimensions from the map header.

Examples:

| Map | Names | Landscape placements |
|---|---:|---:|
| Editor `test.map` | 325 | 13 |
| Tutorial 1 `i_001.map` | 704 | 46,659 |
| Campaign `c1_01.map` | 704 | 12,235 |

Names include landscape elements such as trees, waves, snow and buildings. The records connect positions to those names. Their relationship to the separate `oibm` layer is not yet assumed to be one-to-one.

## Commands

```bash
# Synthetic tests; no Cultures installation required.
odin test src/cultures -collection:traditions=src

# Validate all supported maps (with the rest of the corpus) against an installation.
./bin/traditions.exe --game "D:/GOG Games/Cultures" --check

# Terrain composition of one map.
odin run tools/probes/terrain_report.odin -file -collection:traditions=src \
    -- --game "D:/GOG Games/Cultures" c1_01
```

## Next analysis steps

1. Compare small editor maps whose terrain is visually inspectable in the original editor to associate each layer with geometry and terrain.
2. Relate `nall` placements to object-layer values without assuming a one-to-one representation.
3. Determine `tocx`, `cesx`, and footer record boundaries and cross-check them against roads, textures, and mission startup coordinates.
4. Only then build further engine map structures from the decoded values; do not assume the original's serialized dimensions map one-to-one onto current vertices.
