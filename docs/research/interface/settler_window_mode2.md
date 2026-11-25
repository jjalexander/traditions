## Settler window for women and children (mode 2), and what was still unknown in mode 1 — Cultures Build 227

I rebuilt the mode 2 panel from the recipe below and compared it with orig-70 (Ragna). Of 40,051 compared pixels, 2 differ, and both lie outside the board, where the scene shows through a button shadow. The mini-view interior was left out because it is a live scene.
- Rebuild script: (scratch analysis, not kept)
- Rebuilt | capture | mismatch image: (scratch analysis, not kept)

No tracked files were edited, and the original game was not run.

**Evidence labels used below:**
- **[CODE+PIX]**: read from the disassembly and matched pixel-for-pixel in a capture.
- **[CODE]**: read from code only; no capture shows it.
- **[EMP]**: pixel-exact in the captures, but the code path was not traced.
- **[FIT]**: a value fitted from the capture.

### Things every other agent needs first
- **Captures are RGB565.** Each channel is quantised and expanded by bit replication: (c>>3)<<3 | c>>5 for R and B, and the 6-bit equivalent for G. Quantise before comparing. Once quantised, the panels match palette.pcx exactly.
- **Panel placement [CODE+PIX].** The panel's origin is (screenW−w, screenH−h). The board sprite is drawn at origin + hotspot.
  - Mode 2: origin (1708,840), sprite 167 (210x234, hotspot 2,2).
  - Mode 1: origin (1708,700), sprite 123.
  - Both aligned at offset 0,0.
- **Font colour [EMP].** Colour = palette.pcx[nearest(ramp[glyph value])], using the 0x483a30 metric: (|dR|·29)² + (|dG|·65)² + (|dB|·15)², first minimum. Byte order was checked at 0x483a00/0x483a30. It is not a direct ramp lookup.
  - Verified for weiss (style 1) and for darkgrey (style 3: the "Religion" label in orig-72 matches 100%).
  - Each glyph advances by its width + 1. A space advances 3 px.
  - A glyph is drawn at (x + hx, y − 3 + hy).
  - The routines 0x44760e/0x483f20 themselves are not traced.
- **Bevel 0x4476d6 (style 1, thickness 1) [CODE+PIX].**
  - Top and left edges: style field 2 (background_00_dark).
  - Right edge (x+w−1, y+1, 1, h−1) and bottom edge (x+1, y+h−1, w−1, 1): field 1 (background_00_bright).
  - Every texture fill, including 0x4476a4, is tiled from the origin of its own strip or rect, not from the panel origin.
- **0x48d1a0(dx,dy):** x −= dx, y −= dy, w += 2dx, h += 2dy. The call with (−1,−1) shrinks the rect by 1 on each side.
- **Percent bar 0x4477f0, 16-bit path at 0x447884 [CODE+PIX].**
  - It swaps colorbar_00's palette into the surface and draws pct·w/100 columns.
  - Column i uses colorbar index min(255, (i·100/w)·255/100), with w = the inner width.
  - Colours come directly from colorbar's palette (no nearest-colour lookup).
- **Buttons [EMP].** The icon and its shadow are both clipped to the button rect; adding this clipping removed 64 mismatches. The shadow comes from vg_gui_icons_masked at the same anchor (hotspot −8 against the icon's −10, so the shadow sits 2 px right and down). It halves each RGB565 channel of the pixel underneath.

### (a) Mode 2 layout (panel-local coordinates, 212x240)

| Element | Position and source | Evidence |
|---|---|---|
| Board | Sprite 167 at (0,0) + hotspot (2,2), plain palette | CODE+PIX |
| Mini-view | Rect (26,25,54,60) from the panel table. It has a 1-px style-1 bevel (dark at top/left, bright at right/bottom); the live view fills the inside (27,26,52,58). Who draws the bevel was not traced. | Rect CODE+PIX; bevel EMP |
| Heart | Sprite 256 + (100 − life·100/200)/10, drawn at (101,35) with draw mode 1 and remap `sign_player%02d` (0x44e27a–0x44e2d1). life = byte [0x412f1f(cr)+0x12a]. | CODE+PIX |
| Heart tooltip | Rect (94,28,14,14), text "%d%%" of life (0x44e2f8–0x44e31c). This answers r5's question about the unknown hover rect next to the name. | CODE |
| Name | (110,28), style 1, text from 0x412194 (0x44e33c) | CODE+PIX |
| Rename mode | When [panel+0xf4] != 0 (0x44e347–0x44e3ad): x starts at 110 and moves left when the text is wider than w−5; a white caret (colour 0x4638e8) is drawn at (x+textwidth, 28) with height 10 via 0x48a5b0. | CODE |
| Type line | "Woman" at (94,41), style 1 (0x44e3c3). Source: 0x4125b3 (creature-type record) → 0x402f96 → GetText(lib 4, [rec+0x1cc]) = CreatureType NameText 73. Girl, Boy, Babygirl and Babyboy are NameText 74–77. It is not ONGAME_MISC 387. | CODE+PIX |
| Status icons | Walks table 0x4a6518 (10 records of 24 bytes) and draws only the entries visible for this creature (0x44d33c). x starts at 97 and grows by 16 only for visible entries. The icon is drawn at (x+7, 76) plus its hotspot: lit sprite (+0xc) if 0x44d386 says so, otherwise dark sprite (+0x10). Each icon has a tooltip rect (x,69,14,16). A lit icon with a non-zero percentage (0x44d47e) also gets a style-2 fill and a percent bar in (x+1,83,12,3), with tooltip "%s - %d%%". | CODE+PIX (Ragna: dark 212, 214, 216, 218, 224 at anchors 104/120/136/152/168,76, all exact); lit path CODE only |
| Info lines | Start at (27,95), style 1, 12 px per line. A line wraps at the last space that fits within surfaceWidth − 20 = 192; the next line stays at x=27 with leading spaces skipped (0x451e41). | CODE+PIX ("* Ragna is looking for company.") |
| Food, Sleep | Labels at (40,174) and (40,186), always style 1. Bar: bevel (100,y,68,7) for y = 176 and 188; style-2 fill (background_00_dark) of the inner (101,y+1,66,5); colorbar percent bar. pct = word[obj+0x126]·100/10000 (Food) and [obj+0x128]·100/10000 (Sleep), obj = 0x412f1f(cr) (0x44e749–0x44e838). | CODE+PIX; 41% and 84% are FIT |
| Function bar | Buttons with flag 0 that apply to this settler, laid out at (11+20i, 210, 20, 20) with the icon at the rect centre (+10,+10), small remap. Ragna shows 125, 143 and 232; 118/119/120 are absent (no workplace, home or spouse). | CODE+PIX |
| Minimise, close | Minimise 121 at rect (161,10,19,19); close 122 at (183,10,19,19). Icon anchor at +9,+9, small remap. | CODE+PIX |

**Info line order in mode 2 [CODE]** (0x44e51f–0x44e749):
1. Non-adults only: text 105 "· %s is %d years old", with 106 "He" if male or 107 "She" otherwise, and age = [obj+0x154]/3.
2. If 0x45cfac(owner,5,id) holds and a wish-partner exists: text 119 "* wants to marry %s".
3. Adult females: text 120 "* would like a child", raw, when [0x412170()+0x22] != 0xffff. Text 120 is emitted again when 0x45cfac(owner,6,id) && 0x412adf() hold; the code really does emit the same text twice.
4. If 0x412bb4(2) != 0: text 123 "* ate %d times recently".
5. Human adults: "* " (0x4b3840) followed by 0x412f2a()→0x455b8c(buf). Ragna's line matches CREAT_FEEDBACK row 36 "is looking for company", which suggests the line is built as name + text + "."; that construction is inferred.

**Absent from mode 2:** education bar, diplomas listbox, Entertainment and Religion rows, needs icons, pips, "+" buttons and the bonus-points line.

**Status-table visibility.** The first dword of each record is four bytes, one per class: [soldier, adult male worker, adult woman, non-adult].
- Adult women: entries 5–9.
- Non-adults: entries 5, 7, 8, 9 (entry 6, the rings, is hidden).
- Male worker: entries 1–9.
- Soldier: entries 0, 4–9.

Each record holds:
- +4: kind (0x44d386). 1 = has workplace (0x41247b); 2 = has home (0x41245b); 3 = married or partner (0x4124b5); 4/5/6 = home stock bytes +0x6a/+0x6b/+0x6c != 0 (percentage = stock·100/40); 0 = word[obj+0x138] & mask.
- +8: need mask.
- +0xc / +0x10: lit / dark sprite.
- +0x14: goods id.

### (b) The predicates that pick mode 1 or mode 2 [CODE]
Each predicate reads byte +0x18e of creature-type record [0x4bcf80] + [cr+4]·0x1d4:
- 0x41203b: bit 1
- 0x41201b: bit 2
- 0x412059: bit 4
- 0x412079: bit 8
- 0x412099: (flags & 0x30) == 0
- 0x4120bd: bit 16
- 0x4120de: bit 32

**Where the flags come from [inferred].** The CIF parser ORs every numeric argument of the `MasterType` keyword into this field (0x402940–0x40295f, `or word [esi+0x18e], ax`). This rests on the keyword hash 'mtyp' and on the CIF data:
- 1 = animal
- 2 = human
- 4 = male
- 8 = female
- 16 = child (girl_00 "2 8 16", boy_00 "2 4 16")
- 32 = baby
- 64 = master (all *_master)
- 128 = soldier (all soldier, spearman and archer types)

Corroboration: 0x402fb1 tests bit 7 together with job ∈ {40, 44, 79..81}, which are the archer types.

**So:** 0x412059 = male, 0x412079 = female, 0x412099 = adult, 0x41201b = human.

**Mode choice (0x44cd0d–0x44cd59):** mode 1 needs adult AND male; everything else is mode 2. That means women, girls, boys and both babies. An animal (MasterType 1) would also fall to mode 2 by this predicate, though whether animals can be selected was not checked. The same pair gates the Change Trade fill, so it lists jobs only for adult men.

### (c) The heart's remap [CODE+PIX]
- 0x42a3a5(owner = creature byte +3) reads NN = [0x4bce13 + 0x33·owner].
- 0x42b74f forces NN to 0 when NN ≥ 10, then takes name table 0x4ac944[NN] = "sign_player%02d" and resolves it through 0x4078ac.
- `sign_player00` applied to sprite 256 at (101,35) matches 100% in orig-70, orig-71 and orig-72.
- sign_player01–09 give errors of 38–87.
- Only NN = 0 is verified for player 0's settlers. Do not assume NN equals the player index.

### (d) Master education bar and the bit-7 skip
- **Master bar [CODE+PIX].** 0x463906 returns byte [0x4bdd24], which is [0x4bd878+0x4ac]. 0x463275 sets it to nearest(0,200,0), which is palette.pcx index **235 = (39,195,123)**.
  - The inner (95,55,49,3) of Herjolf's bar is all (33,195,123) in RGB565.
  - The bevel (94,54,51,5) matches too.
- **The other GUI colours set at 0x463275 [CODE]:**
  - 0x4a4 black → index 0
  - 0x4a5 white → 48
  - 0x4a6 (255,55,55) → 210
  - 0x4a7 (120,120,120) → 56
  - 0x4a8 (70,70,70) → 60
  - 0x4a9 (170,170,170) → 53
  - 0x4aa (255,230,0) → 2
  - 0x4ab (0,0,200) → 223
  - 0x4ad (130,70,20) → 185
- **Bit-7 skip [CODE+PIX].** Bit 7 is MasterType 128, the soldier flag (0x44d785). Thrand the archer (orig-71) has 0 overlay pixels in the education-bar rect, while Herjolf has 255 of 255.

### (e) Needs bar [CODE+PIX]
The bar is the colorbar_00 gradient cut at pct·inner_w/100 columns, drawn over a background_00_dark fill of the inner rect, inside a style-1 bevel. It is exact in both modes:
- Mode 2: inner width 66; Ragna 41% and 84%.
- Mode 1: bevel (22,y+10,48,5), inner width 46; Herjolf 27%, 81%, 81%, 100%.

The texture is anchored at the inner rect's origin; anchoring at (0,0) gives only 4–25% matches.

### (f) The 10-pip characteristic display [CODE+PIX]
- Value = byte [0x412170(cr) + 0x25 + k] (0x416ec5).
- The code computes value·100/10/10, which cancels, so lit pips = the raw value.
- Pip i (x = 134+3i for i = 0..9, y = rowY+5, hotspot 0,0) is drawn as sprite 286 when i < value, otherwise 287. There is no clamp; exactly ten pips are drawn. One pip is one point.
- Captures: druid 1/1/3/1, archer 1/1/1/3.
- k is the row index, so the rows are Strength, Endurance, Rhetoric, Piety. This agrees with the tooltips of the "+" buttons 11034–11037.

**Needs-row table 0x4b37e8 (20-byte records, mode 1).** This answers r5 open question #4, which icons go in each row:

| Row | Label text | Unknown field | Icon x=105 | Icon x=123 | Characteristic / kind |
|---|---|---|---|---|---|
| Food | 382 | 20 | entry 4 | entry 7 | 0 |
| Sleep | 383 | 21 | entry 4 | entry 8 | 1 |
| Entertainment | 384 | 22 | entry 6 | none | 2 |
| Religion | 385 | 23 | entry 9 | none | 3 |

Other mode 1 row details:
- The label is style 1, or style 3 when the creature type's need field from 0x4087c5 is 0.
- Entertainment and Religion percentages = 0x45a233(0/1)·100/250.
- Hover text "%s %d%%".

### Not resolved
- The meaning of the third record field (20–23) in table 0x4b37e8.
- Which code draws the mini-view bevel.
- The text-colour and shadow routines themselves (the rules above are empirical).
- The `0x45cfac(owner, 5|6, id)` gates.
- The duplicated text-120 condition.
- The exact string that 0x455b8c builds.
- No capture of a child's window exists, so the age line and the four-icon set are code-only.

### Files (scratch analysis, not kept)
- g.py — archive, sprite, palette, remap and RGB565 helpers, plus `nearest()` (scratch analysis, not kept)
- font.py — FNT decoder and layout (scratch analysis, not kept)
- align.py — panel alignment (scratch analysis, not kept)
- tm.py — sprite template match (scratch analysis, not kept)
- txt.py — text fit (scratch analysis, not kept)
- bar.py and edge.py — bar and texture-anchor checks (scratch analysis, not kept)
- pips.py — pip reader (scratch analysis, not kept)
- compose2.py — full mode 2 rebuild (scratch analysis, not kept)
- diff_70.png, diff_71.png, diff_72.png — overlay masks (scratch analysis, not kept)
- compose2.png — rebuild comparison (scratch analysis, not kept)
