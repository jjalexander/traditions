# How a workshop shows its goods: world piles and the house window rows

How Cultures.exe shows a workshop's or gatherer's stock in two places: the goods piles drawn on
the house in the world, and the goods rows in the house window. The trigger was the hunter tent,
which showed neither. Both are general to every house with `Stock` rows.

Sources: a disassembly of Cultures.exe read with capstone, and `houses.cif` / `landscapedefs.cif`
read with a scratch probe (scratch analysis, not kept).

## 1. Data

- `Stock <dir> <good> <capacity> <flag> 0 0` rows (type+0x110 count, 16-byte rows at type+0x114:
  dir byte +0, good word +2, capacity word +4, flag word +6, then two dwords +8 and +0xc) [V
  0x403fbd; spec_production.md 2.1].
- `StockGFX <good> "<landscape element>"` (parser 'stog' 0x403f7d): type+0x194 holds the count,
  and the entries sit at type+0x196 + 4n as (good word, landscape element index word). The
  element name is resolved to its index at load time (0x405152) [V]. The record has room for
  8 entries before `Production` at +0x1b6 [I from the layout].
- Installed data: 27 `StockGFX` lines in 26 houses [D houses.cif]. Example, `hunter_tent`:
  `State 2 4`, `Stock 1 4 20 1 0 0` (Pelt out), `Stock 1 2 20 1 0 0` (Food out),
  `StockGFX 4 "Hunter_Tent pelt"`, `StockGFX 2 "Hunter_Tent food"` [D].
- The pile elements are landscape elements in the house's own bob library, with 5 frames. For
  example `hunter_tent pelt` is `FirstBob 7`, `Elements 5`, and `hunter_tent food` is
  `FirstBob 12`, `Elements 5`, both in `house_hunter_tent_packed`/`_masked` with
  `RemapName "Waren_Holz"` [D landscapedefs.cif].

## 2. World piles (house draw, 0x418e4b-0x418faa)

- The piles are drawn right after the house body (0x418e46), so before the Overlay rows and the
  signs [V].
- A storage house (type State 8, 0x419dff) draws no piles (`jne 0x418faa`) [V].
- Every `Stock` row is visited in row order. A row whose flag (+6) is 0 is skipped
  (0x418e86) [V].
- 0x4041c7(good) looks the row's good up in the house type's `StockGFX` entries and returns the
  element index, or 0xffff when there is none [V].
- **With a `StockGFX` element:** units = the row's whole goods (0x41a24c: tenths / 10). Nothing
  is drawn at 0 units. Otherwise the element is drawn with the routine 0x405a99 that draws the
  body, at the house's cell and screen position (same x, y and screen arguments), with frame
  argument units − 1, player 0xff and 0xffff [V 0x418eb8-0x418ef4].
- **Frame choice in 0x405a99:** for a frame argument ≥ 0, the bob is
  `FirstBob + min(arg, Elements − 1)` (0x405ec2-0x405ecf). A negative argument animates by the
  clock instead, as for the body [V]. A 5-frame pile therefore shows frame 0 for 1 good, up to
  frame 4 for 5 goods or more. The element's own offset (+0x3a/+0x3c) is added as for any
  landscape element [V 0x405e56-0x405e63].
- **Selection pulse:** the pile call passes the same flag argument as the body call,
  `([house] >> 1) & 1` (0x418ec7-0x418edd), and 0x405a99 takes its shade from the global
  pulse when that flag is set (0x405ab3). So the piles of a selected house pulse with its
  body [V].
- **Shadow:** whether a pile draws a shadow frame was not read [U]. The engine draws none.
- **Without a `StockGFX` element** (a flag-1 row with no entry): the generic goods pile
  0x403386(good, units) from `goods.cif` is drawn at a cell offset 0x4352d1 computes from the
  row's two trailing values (+8, +0xc) [V 0x418efe-0x418f8b]. In the installed data every
  flag-1 row has a `StockGFX` entry (spec_production.md 2.1), so this path is never taken there
  [D].

## 3. House window goods rows (0x44efe5)

- Called by the workshop window's content (mode 6 and mode 12, 0x44f5d5) as 0x44efe5(house,
  lines, x = lines.left, width = 0). The lines start at (29, 175), which is the name [V 0x44f608].
- Order in the window: the name (0x451f7b), the condition bar row (0x44f1a8: a 45x8 bar at the
  line, then one row of 12, 0x451fc1), then the goods rows [V].
- Gate: the house byte bit 8 (`test byte [house], 8`) [V]; read as "finished" [I]. The rows
  come from 0x41a31a with filter 0: every `Stock` row in row order (good, units), at most 50 [V].
- 0x451fc6 adds 6 to the line y first. Then for each row [V]:
  - the good's icon, GUI sprite `40 + good` (0x435be9: 0x28 + type when the good exists), at
    (x, y + 5) through 0x451f99;
  - the good's name at x + 10 (0x4032f7 picks the goods text by count, 0x40354d);
  - `"%d/%d"` (0x4b3868) with units and the row's capacity (0x41a419), placed at x + 118
    (0x76) with the alignment flag 1 [V]; read as right-aligned there [I];
  - `">"` (0x4aadf0) for an outgoing row, else `"<"` (0x4aadec), at x + 128 (0x80);
  - then one row of 12 (0x451fc1).

## 4. What the engine does with this

`docs/PRODUCTION.md` (stock display) and `src/cultures/viewer_map.odin` (`draw_house_stock`),
`src/cultures/viewer_house_gui.odin` (`draw_house_stock_rows`).
