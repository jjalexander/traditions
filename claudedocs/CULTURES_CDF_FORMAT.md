# Cultures serialized CDF evidence

## Status

The four installed CDF files have only received structural inspection. This
document records confirmed byte observations and rejected assumptions; it is
not a decoder specification. No semantic field mapping has been established
merely from a field's position or from a similarly named textual CIF field.

The files are optional reference data under `data_v.lib`. No proprietary bytes,
artwork, or lookup tables are exported into the repository.

## Inventory and observed framing

A little-endian unsigned 32-bit record count is the first word in all four
files. ASCII names can begin immediately after that word. There is no verified
common signature, version, or shared record layout beyond that initial count.

| Archive entry | Initial count | File bytes | Bytes modulo 4 |
|---|---:|---:|---:|
| `ve_graphics/creatures/z_animation_descriptions.cdf` | 877 | 733,906 | 2 |
| `ve_graphics/landscape/landscapedefs.cdf` | 766 | 129,784 | 0 |
| `ve_graphics/pattern1/patterndefs_normal.cdf` | 359 | 87,606 | 2 |
| `ve_graphics/remaptables/remaptables.cdf` | 138 | 185,530 | 2 |

The differing file alignments rule out a generic mandatory four-byte file
alignment rule. A future reader must establish each format independently and
consume all bytes exactly rather than padding or ignoring unexplained tails.

## Animation CDF observations

The first name is `BaseCharacter_Walk_SW` at absolute offset 4. Subsequent
full walking-direction names occur at offsets 774, 1,544, 2,314, 3,084, and
3,854, giving an observed stride of 770 bytes for these early records. The
stone-walking sequence begins at 6,164 = 4 + 8 x 770.

This is strong evidence for a 770-byte structure in that region, but the reader
must still validate all record boundaries and trailing data before treating it
as a whole-file record stride. In particular:

```text
4 + 877 * 770 = 675,294
733,906 - 675,294 = 58,612
```

Thus a naive fixed-record interpretation leaves 58,612 bytes unexplained.
Those bytes cannot be discarded as padding. The final inspected bytes contain
increasing 16-bit values followed by `cd cd`; their role is unknown.

Within the first 770-byte structure, relative byte inspection establishes:

- offset 0: NUL-terminated/padded ASCII `BaseCharacter_Walk_SW`;
- offset 72: ASCII `Base_Charakter_packed`;
- offsets 96 through 701: a sequence of short, length-prefixed ASCII names such
  as `Overlay_Head_00` and `Overlay_Cap_00`;
- offset 724: ASCII `Base_Charakter_masked`;
- the final portion contains the 16-bit sequence 0 through 11.

The first structure also contains raw words including `0c 00 01 00 0c 00` and
values `100`, `100`, and `0xffffffff`. They are preserved as observations, not
assigned field names. Although several values resemble the companion textual
animation declaration, matching by position alone would not prove semantics.

The number 877 also equals the number of textual animation declarations, but
that correspondence alone does not validate record boundaries, duplicate-name
handling, frame-array ownership, layering, or fallback behavior. In particular,
the CDF work does not resolve the 31 shadow references still reported as
unresolved by the animation reader. The 64 Base_Charakter_2_packed references
resolve once the BMD's first bob index (header offset 4) is subtracted.

## Landscape CDF observations

The first inspected names and absolute offsets are:

| Name | Offset |
|---|---:|
| `miller_house flour` | 4 |
| `residence_tent` | 147 |
| `particle_hearts` | 432 |
| `woodworker_tent` | 557 |
| `hunter_tent` | 898 |
| `stonecollector_tent` | 1,243 |
| `fisher_tent` | 1,580 |
| `stock_tent` | 1,889 |
| `joiner_tent` | 2,226 |
| `farmer_tent` | 2,553 |
| `clayworker_tent` | 2,844 |
| `woodworker_tent wood` | 3,191 |

These unequal gaps demonstrate that the inspected region cannot be parsed as
one fixed-width record stride. The file also contains names of packed/masked
BMD libraries. Their exact fields and the relationship between a landscape
record and those libraries remain unknown.

## Pattern CDF observations

After the count, the file begins with bytes `00 00 01 00`; ASCII
`Meadow Bright 01` begins at absolute offset 8. NUL-padded strings `meadow` and
`meadow bright` follow in the first structure.

The textual companion's first inspected `Name` value, `Border 1`, occurs at
4,308 in the CDF rather than at its first record. Other inspected names have
unequal gaps. Therefore serialized records must not be zipped with CIF
sections by ordinal or presumed to have the same ordering/grouping. Repeated
8-bit runs and `ff` bytes near the file tail are retained as opaque data.

## Remap-table CDF observations

The count is followed by ASCII `Indianer` at offset 4 and then opaque binary
data after its padded name region. Printable runs inside the binary payload
are not automatically strings. Names such as `Player09a` and `Player09b` occur
near the tail, but record widths, table lengths, index bases, and palette
semantics have not been established.

Do not infer that these serialized tables are equivalent to the textual GUI
remap/palette declarations. Their color transformation behavior still needs
independent structural and visual evidence.

## Requirements for a future decoder

1. Establish exact record boundaries, string widths/length prefixes, array
   lengths, and any trailing tables per CDF format.
2. Account for all bytes and reject truncation, impossible counts, and unknown
   trailing data instead of accepting a convenient prefix.
3. Correlate CIF and CDF values only where multiple independent fields provide
   evidence; never assign semantics solely by matching structure positions.
4. Preserve duplicates, ordering differences, embedded binary payloads, and
   unexplained values. Do not silently normalize original irregularities.
5. Add installation-independent synthetic tests and an optional whole-corpus
   check before calling a reader supported.
6. Keep palette, remapping, animation composition, and fallback behavior marked
   unresolved until original-renderer comparisons establish them.

Related verified readers and format evidence:

- `CULTURES_GRAPHICS_FORMAT.md` for PCX, BMD, FNT, and textual animations;
- `CULTURES_UI_FORMAT.md` for GUI/layout declarations;
- `tools/cultures_archive.py` for the container and strict CIF framing.
