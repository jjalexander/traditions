# Cultures graphics formats: PCX and BMD

This document records byte-level findings from the optional installation at
`D:\GOG Games\Cultures`. It does not authorize asset redistribution. The readers in
`src/cultures/graphics.odin` inspect archived data in memory; they do not export proprietary
images. The engine's build and synthetic tests do not require the installation.

## Reproduce

```sh
odin test src/cultures -collection:traditions=src
./bin/traditions.exe --game "D:/GOG Games/Cultures" --check
```

`tools/probes/sprite_sheet.odin` writes a BMD sprite range as an image for inspection.

The synthetic tests use no original files. The optional corpus check currently validates all
349 installed PCX images (11,371,462 cropped pixels), all 329 BMD libraries (229,865 sprite
records and 3,196,746 rows), and all 36 FNT fonts (3,989 bitmap glyphs and 44,833 stored rows).
These totals include empty BMD sprites and glyph slots.

## PCX

Every installed `.pcx` entry uses the same standard variant:

- Byte 0 is manufacturer 10, byte 1 is version 5, byte 2 selects RLE, and byte 3 is eight bits
  per pixel.
- Little-endian unsigned coordinates at bytes 4–11 define inclusive bounds. Width is
  `xmax - xmin + 1`; height is `ymax - ymin + 1`.
- Byte 65 is one plane. The little-endian unsigned stride at byte 66 is at least the image width
  and may include padding.
- Bytes 0–127 are the header. RLE data follows. Controls whose top two bits are set repeat the
  next byte `control & 0x3f` times; all other bytes are literal pixels.
- The final 769 bytes are palette marker 12 followed by 256 three-byte RGB entries.
- The reader requires exact decompressed size and exact consumption of the image stream. It
  crops stride padding and exposes indexed pixels plus RGB palette lookup.

No installed PCX required planar, 24-bit, or palette-free decoding.

## BMD directory and blocks

BMD libraries have version **25** and store independent sprite records that share a compressed
row stream and row table.

### Nonempty header

| Offset | Type | Verified interpretation |
| ---: | --- | --- |
| 0 | u32 | Version 25 |
| 4 | u32 | First bob index: the bob number of record 0. The original subtracts it before every lookup and skips a bob at or past `first + record count` (0x484760, 0x487af0). It is 2800 in `base_charakter_2_packed` and zero in every other installed BMD |
| 8 | u32 | Sprite-record count |
| 12 | u32 | Compressed row-stream length |
| 16 | u32 | Row count |
| 20 | u32 | Duplicate row count |
| 24 | u32 | Unknown; varies by library |
| 28 | u32 | Unknown; usually zero, observed values also include 1 and 88 |
| 32 | u32 | Directory block tag 10 |
| 36 | u32 | Directory byte length, exactly `record_count * 28` |

Each 28-byte directory record is:

| Offset | Type | Verified interpretation |
| ---: | --- | --- |
| 0 | u32 | Row encoding: 1, 2, or 3; zero denotes an empty placeholder |
| 4 | i32 | Stored horizontal hotspot/origin offset; commonly negative |
| 8 | i32 | Stored vertical hotspot/origin offset; commonly negative |
| 12 | u32 | Width in pixels |
| 16 | u32 | Height in rows/pixels |
| 20 | u32 | First global row-table index |
| 24 | u32 | Zero in the inspected corpus |

Encoding-zero records have zero width, height, and row offset and add no rows. Nonempty record
intervals need not appear in row order in the directory. After sorting by first row, however,
they exactly cover the row table without gaps or overlaps.

The directory is followed by two blocks, each introduced by `(u32 tag, u32 length)`:

1. Tag 10 and the header's compressed-stream length, then the compressed bytes.
2. Tag 10 and `row_count * 4`, then one little-endian u32 per row.

The second block must end exactly at end of file. Empty installed libraries are 32-byte headers
containing version 25 and zero for seven following fields, with no directory or data blocks.

## BMD row table and compression

For a normal row entry, bits 0–21 (`entry & 0x3fffff`) hold the compressed row's byte offset
into the row stream. Bits 22–31 (`entry >> 22`) select the destination horizontal pixel origin.
They are not a payload length or remap flag. Rows may share offsets and may point backward. A
row ends at the next greater distinct offset, or at compressed-stream length for the last stored
row. Decoding starts at `y * width + pixel_origin`; an origin greater than the declared width is
rejected as `Run_Overflow`.

Entry `0xffffffff` skips that row without changing its zero-initialized destination. It does not
copy the preceding decoded row, and a leading empty row is valid. Empty rows can also be
represented directly in the compressed stream. Sparse pixels and encoding-3 coverage both use
the selected horizontal origin.

### Encoding 1: sparse rows

- A zero control ends the row.
- A control with bit 7 set advances by `control & 0x7f` transparent/zero pixels.
- A nonzero control with bit 7 clear copies that many following bytes as pixels.
- Unspecified trailing pixels stay zero.
- Runs cannot exceed record width, literals cannot exceed the row boundary, and bytes after a
  terminator are rejected.

### Encoding 2: masked runs

- A zero control ends the row.
- A nonzero control is not followed by a value byte. Its low seven bits are the run length.
- With bit 7 set, the run skips destination pixels. With bit 7 clear, the run shades destination
  pixels. The next byte is immediately the next control.
- Unspecified trailing pixels stay uncovered.
- Runs and terminators are bounded exactly as for encoding 1.

Encoding 2 is the original masked drawing variant. Both its 16-bit and 32-bit disassembly paths
read only controls: for example, `0x485cf7–0x485d2c` skips or shades runs without consuming a
payload value. The 8-bit path remaps covered destination indices, while the 32-bit path shifts
every covered destination red, green, and blue channel right by one (`RGB >> 1`). The raylib
renderer targets the demonstrated 32-bit behavior with flat black at 128/255 alpha and no
additional shade multiplier.

### Encoding 3: count/value rows

- A zero control ends the row.
- Otherwise the control is followed by one value byte. The value is emitted `control & 0x7f`
  times.
- Unspecified trailing pixels stay zero and uncovered.
- Runs and terminators are bounded exactly as for encoding 1.

Encoding 1 supplies the original normal/remapped packed paths. Encoding 3 reaches a separate
direct-index drawing branch rather than either ordinary packed case. Its observed caller supplies
254 as an inclusive value threshold: written indices 0–254 address the runtime palette directly,
255 skips pixels, and unspecified trailing pixels are untouched. The reader retains a coverage
mask for encoding 3 so explicit black/index zero remains distinct from transparent 255 and
unwritten trailing zero-filled storage. This special path does not apply a named remap. Encoding
values alone do not establish every composition or remapping rule.

The original `Shadow` CDF table supplies the default 8-bit destination-index transform.
`ShadowRemapName` overrides it for the declared smoke/fire/campfire cases, while the separate
32-bit path uses the RGB-halving operation above. `ShadingFactor` remains authored declaration
data used by other paths; it is not an extra multiplier on completed 32-bit shadows.

## FNT fonts

Installed fonts use a related sparse-row container with three tag-10 blocks after a 40-byte
header:

| Offset | Type | Verified interpretation |
| ---: | --- | --- |
| 0 | u32 | Header size 40 |
| 4 | packed u16s | Low: declared glyph count; high: line height |
| 8 | u32 | Version 25 |
| 12 | u32 | Zero |
| 16 | u32 | Number of glyph directory slots |
| 20 | u32 | Compressed row-stream length |
| 24 | u32 | Distinct row-table count |
| 28 | u32 | Logical row count, exactly the sum of glyph heights |
| 32 | u32 | Unknown |
| 36 | u32 | Unknown |

The first block has `glyph_slots * 28` bytes and uses the same record layout as BMD: encoding,
two signed origin offsets, width, height, first global row, and zero flags. The directory index
is preserved as the glyph code. Encoding-zero slots have no bitmap, dimensions, or row offset;
all installed bitmap glyphs use sparse encoding 1. The declared glyph count need not equal the
number of nonempty bitmap slots, so it is retained as metadata rather than treated as a directory
size.

The remaining blocks are the compressed stream and four-byte row entry table, with exact stream
sizes and end-of-file validation. Glyphs may share complete rows; sorted glyph intervals may
overlap, but their union must cover the table without gaps. This is why logical row count can
exceed the stored row count. Row entries use the same layout as BMD: the low 22 bits select the
compressed offset, the high ten bits select the destination horizontal pixel origin, and
`0xffffffff` leaves that glyph row empty rather than copying another row. Origins beyond glyph
width are rejected.

FNT has one important difference from BMD row compression: an entry can point inside another
row's encoded commands to share an encoded suffix. FNT therefore decodes from its own stream
offset to its own zero terminator at the selected pixel origin and declared glyph width. It must
not stop at the next referenced offset. Sparse control semantics are otherwise the same as BMD
encoding 1.

The reader exposes all glyph slots, metrics, indexed pixels, and glyph lookup. Mapping character
encodings to these slots and converting glyph values to font colours still require text/UI
comparison; glyph coverage alone does not establish text rendering parity.

## CIF text containers and animation declarations

`parse_cif` (`src/cultures/cif.odin`) validates the complete installed CIF framing: signature 65, version 1,
matching line counts, tag 10, a four-byte offset per line, a second version-1/tag-10 text block,
and exact end of file. Offsets must be strictly increasing and in bounds, lines must be
NUL-terminated, and line kinds must be 1 (section) or 2 (key/value). `decrypt_cif_block` decrypts
the index and text blocks, each with an independently seeded substitution stream. All 178 installed CIF files pass,
covering 71,318 lines.

`parse_animations` (`src/cultures/animation.odin`) parses the textual `AnimationType` declarations in
`data_v/ve_graphics/creatures/z_animation_descriptions.cif`. It preserves:

- Packed and shadow library names and offsets.
- Frame count, possibly fragmented `Bobs` lines, and speed.
- Mode, carry-good remap table names, start/end directions, events, event sounds, and replays.
- Source order, including the duplicate name `Woman_00_Wait_02`; names are not unique keys.

Direct frame indices are `BobOffset + Bob` and, for the shadow,
`BobOffset + Bob + ShadowBobOffset` (Cultures.exe 0x414ce1), each less the
library's first bob index. Strict `validate_animation` rejects out-of-range supplied libraries.

Declared velocities in the installed animation table are only **6** (12
animations) and **12** (865 animations). The sprite inspector reads the value as
hundredths of a second per frame (60 ms and 120 ms), prints the declared value
next to the frame count, and pins its clock for smoke captures; the original
cadence has not been measured against a capture, so an alternative reading
(frames per second, or multiples of a game tick) is not ruled out.
The optional installation audit parses all 877 animations and 37,460 frames; 846 declarations
have in-range packed/shadow indices. Packed indices are read relative to the library's first bob
(header offset 4): the 64 `Base_Charakter_2_packed` references once reported as out of range,
Indianer/juggling/snowball declarations among them, all resolve once 2800 is subtracted. The
audit still reports 31 unresolved shadow references, primarily aquatic animations.
These anomalies are not silently remapped, discarded, or claimed to be working animation chains.
They require original-renderer observation or additional layer/fallback evidence. An empty shadow
library name is preserved and does not require a shadow BMD.

Synthetic CIF and animation tests are installation-independent. Installed-corpus diagnostics
use the native viewer and require the original installation explicitly:

```sh
odin test src/cultures
traditions --game PATH_TO_ORIGINAL_INSTALLATION --check
```

## Still unknown

- BMD header fields 4, 24, and 28.
- The high bit on encoding-three count/value controls.
- Palette/remap selection and exact colour conversion for sprite encoding values, except the
  established GUI style paths above: a style's retained PCX palette resolves its own pixels
  directly, while the weighted nearest-colour table (`15/65/29` R/G/B, first minimum wins) is the
  8-bit display-palette quantisation used when the composed index is written into an 8-bit surface.
- Render-order and composition rules for related packed/masked libraries.
- GUI-specific placement variants beyond the common BMD landscape rule. The original common
  landscape drawer copies the signed directory fields into a rectangle at `0x48479b`, passes draw
  coordinates at `0x4847b0–0x4847ba`, and adds both offsets at `0x48d180`; packed and masked
  landscape sprites therefore use `draw origin + signed hotspot`.
- Manual visual comparison of decoded sprites against the original renderer.
- FNT header fields 32 and 36 and colour semantics outside the demonstrated GUI style-palette path.
- Serialized CDF record layouts and semantics; CIF animation declarations are readable text but
  are not a CDF decoder. Early byte observations are recorded separately in
  `CULTURES_CDF_FORMAT.md` without promoting guessed fields to a format.
- Layering, fallback, and aquatic-shadow behavior around the 31 unresolved CIF shadow references.
- Runtime timing and semantics of animation events, directions, modes, sounds, and replays.
