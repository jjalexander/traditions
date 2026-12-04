# How the original stores and draws roads (Dec 2026)

Read from Cultures.exe (GOG Build 227) with a scratch disassembly. Checked against the shipped maps
and the road atlas with scratch programs (not kept). This complements construction.md §9: there,
the orders and the builders; here, what a road cell is in the map and how it is drawn.

## 1. The `rtsm` value of a cell [V, D]

The map layer `rtsm` (one u16 per cell, `[0x4bd048]`) holds the marks: roads, water holes and the
0x20 kind.

- **Own mark.** Bit 0 set means the cell has a mark. Bits `& 0x30` hold its kind: 0 is a road,
  0x10 a water hole, 0x20 the third kind (construction.md §9; wells_growth_planting.md §2).
- **Placing a mark.** 0x41f3b0 writes `(old & 0xff01) | kind | 1`. A road (0x41f490) first needs
  0x41f5f8 to pass: all six triangles round the cell have pattern flag 0x10, which every land
  pattern carries (`GroundFlagSet 4 8 16`) and water, cliffs and the border do not. It then clears
  the 0x20 marks on the six neighbours (0x41f55a).
- **Neighbour bits, 0x41f26c.** After every change, 0x41f331 recomputes the low byte of the cell
  and of the three cells that have it as a neighbour: x−1, the cell up-left of that (direction 5),
  and the cell above. The low byte of a cell is:

  | Bit | Meaning |
  |---|---|
  | 0 | the cell's own mark |
  | 1 | the cell to the east, (x+1, y), has a mark |
  | 2 | the cell down-left has a mark |
  | 3 | the cell down-right has a mark |
  | 4-5 | the kind for the downward triangle: the cell's own kind; with no own mark, the down-left and down-right neighbours' kinds ORed |
  | 6-7 | the kind for the upward triangle: the cell's own kind; with no own mark, the east and down-right neighbours' kinds ORed (shifted up 2) |

  Down-left and down-right are the engine's `cell_neighbours` row below: x−1 and x on even rows,
  x and x+1 on odd rows. 0x423eda steps the six directions: 0 east, 1 and 2 the row below, 3 west,
  4 and 5 the row above. 0x42405c is x+1 and 0x424074 is x−1.
- **Bit 8** is set per cell by the loop at 0x41f700 from 0x41f780; not read further [U].
- **Checked on data [D].** In every shipped map, each of the 580,021 non-zero `rtsm` cells has
  bits 1-3 exactly as its neighbours' bit 0 gives them, with 0 mismatches. The stored files carry
  the bits; they are not computed at load only.

## 2. Drawing: a second triangle mesh at cell resolution [V, D]

Roads are not terrain patterns. The authored `apem`/`bpem` layers hold no road pattern anywhere:
scanned over all 14 maps with roads, 4,967 road cells, no triangle uses set 255. 0x407102 is not a
mapping from authored to displayed patterns; it is a plain search of the pattern table for a
(set, id) pair, returning its index or 0xffff. 0x41f0ff uses it to turn the authored layers into
pattern indices.

The terrain draw (around 0x40b09d) reads each cell's `rtsm` value (0x41d23d) and draws up to two
small triangles over the terrain. Their corners are the cell and its neighbours, at the cell
positions, which are the midpoints of the terrain vertices:

- **Downward triangle** (cell, down-right, down-left), drawn when `value & 0xd` (0x40b470). The
  index is `(own?1) | (down-left?2) | (down-right?4)`, minus 1, so 0..6. The kind is
  `(value >> 4) & 3`. The pattern's A texture triangle is used: corner 0 is the cell (top),
  corner 1 down-right, corner 2 down-left.
- **Upward triangle** (cell, east, down-right), drawn when `value & 0xb` (0x40b5f2). The index is
  `(own?1) | (east?2) | (down-right?4)`, minus 1. The kind is `(value >> 6) & 3`. The pattern's B
  texture triangle is used: corner 0 is the cell, corner 1 east, corner 2 down-right.
- **The pattern** for (kind, index) comes from a table (`[0x4bcac0]+0x80`, 29 words per kind:
  `patterna` at word 15, `patternb` at word 22), loaded from `data_v/ve_graphics/roads/road.cif`
  [D]. It has three sections:
  - `road`, set 255;
  - `river`, set 210, which draws the water holes;
  - `snow`, set 211, the 0x20 kind.

  In each, `patterna` and `patternb` list the same ids for index 0..6: 2, 1, 4, 0, 5, 6, 3. With
  set 255 that is Road2, Road1, Roadx0, Road0, Roadx1, Roadx2, Road_full.
- **Checked on the atlas [D].** In `text_255.pcx`, near each corner of the 7 road patterns' A and
  B triangles, the art is either fully opaque or fully transparent (palette index 0). For every
  index, the opaque corners are exactly those whose bits are set under the corner order above.
  An example is index 0 (own only), Road2: only corner 0 is opaque. Which screen corner is which
  neighbour is fixed by the triangle's shape: the A triangle points down, the B triangle up [I].
- The light at a cell corner is the mean of the two terrain vertices it lies between: the draw
  passes `(a + b) / 2` for x, y and light [V].

## 3. Consequences for the engine

- Roads, water holes and the snow kind are all drawn the same way. They differ in the pattern set
  their kind selects.
- The corner mask can be computed at draw time from the neighbours' bit 0 and kind. The engine's
  `economy_dig_hole` writes only the cell's own value, not the neighbour bits.
- Road patterns have no `Resistance` field. The land patterns' `Resistance` is 2 (stone, some
  snow, smooth, clay and concrete variants 3), water 1-2 [D patterndefs_normal.cif]. The pattern
  record is 0xac bytes (0x407102's stride), so the path search's terrain value at `+0x72` of
  `[0x4bcf70]` is read from the pattern table [I: the `Resistance` field]. A road-to-road step
  (cost 1) is therefore half an ordinary land step (2) (pathing.md; needs/fork_b.md §4).

## 4. What paving removes from the cell [V]

Read from Cultures.exe with a scratch disassembly, Dec 2026.

- **0x43664b** (action 3 of BuildStreet's last replay, construction.md §9.3) calls 0x41f490 to
  place the road. If it fails, nothing else happens. Otherwise it calls 0x4404f1(cell, 1) on
  `[0x4bd834]` [U: what that object is], then 0x41e7f3(cell). When that returns 0xffff (no house
  at the cell), it calls **0x41e6c6(cell)**.
- **The cell's object word.** 0x41d0a7(x, y) reads one u16 per cell from `[0x4bd034]`
  (combat/buildings.md):
  - 0xffff means nothing is there;
  - bit 15 set means a house, index `& 0x1fff` (0x41d35c; 0x41e7f3 returns that index);
  - bit 15 clear means a landscape element, index `& 0x3ff` (0x41d345).
- **0x41e6c6** reads the word. For a landscape element it calls **0x41e25a(cell)**. Its branch for
  bit 15 with bit 14 (0x41833a) cannot be reached from 0x43664b, which has already ruled out a
  house.
- **0x41e25a** removes the cell's landscape element, whatever it is:
  - calls the element type's handlers at +0x5c and +0x60 of its 0x6c-byte record at `[0x4bcf8c]`
    when set [I: they undo its area stamps];
  - when the record's byte +0x29 has 0x08 set, calls 0x42c5ee on `[0x4bcf64]` [U];
  - writes 0xffff to the cell's word (0x41d103) and calls 0x41d9a4(x, y);
  - for Mode 0x5a (90, the one element `milestone`, rendering/sign_colours.md), takes it off the
    list at `[0x4bd068]` (0x42ed0d, 0x42ec84) [I: the signposts].
- **What can be there.** 0x41f5f8 refuses a road on a cell whose flag byte `[0x4bd044]` has bit 0,
  the bit an object's BaseArea sets (movement/pathing.md). Trees, rocks and houses therefore never
  stand on a road cell. What paving removes is what does not cover the ground: grass, flowers,
  small plants, and goods lying there, which are landscape elements too (resources.odin header)
  [I: from the BaseArea rule; no element list was checked].
- **The engine** (`economy_pave`) removes every live placement on the cell, since its resource
  field may hold more than one per cell. The walk grid and the view follow the field's changes.
  Signposts are not modelled.
