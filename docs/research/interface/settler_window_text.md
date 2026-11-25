FNT TEXT RENDERING IN THE IN-GAME GUI: verified recipe (Cultures.exe Build 227)

Result: I re-rendered the text with this recipe and compared it with the captures.
- orig-74 Change Trade list, all 9 rows: 1211 of 1211 text pixels match exactly. A diff over the whole row band (x1085..1261, y836..951, the window sprite redrawn plus the text) finds 0 differing pixels out of 20532. So there is no drop shadow, no outline and no blending.
- orig-72 settler window, 12 strings: 2110 of 2112 text pixels match. Both misses are at (1756,982-983), the descender of the 'p' in "Sleep". The need bar at panel (22, y+10) paints over it, so the bar is drawn after the label.

Side-by-side images (capture | re-render | per-pixel check, 3x):
- (scratch analysis, not kept)
- (scratch analysis, not kept)

Scripts:
- Renderer that implements the recipe: (scratch analysis, not kept)
- Comparison driver: compare.py, in the same fnt/ folder (scratch analysis, not kept)
- FNT and ramp loader: fontlib.py (scratch analysis, not kept)
- String locator: match.py (scratch analysis, not kept)
- Style table dump: styles.py (scratch analysis, not kept)
Run each with `python -P`.

## 1. Font (VERIFIED)
- Every string in both captures is **Font00_7.fnt**, in styles 1, 3 and 4.
- The Civilian mask matches only with Font00_7: its 'C' is 9x9, Font00_10's is 11x11.
- Glyph slot = byte − 0x20.
- '[' (slot 0x3B, 13x10) is the hand/crown mark in front of "Druid".
- '*' (slot 0x0A) is the bullet.
- Style table at 0x4b2528 (0x1c-byte records {bg normal, bg bright, bg dark, font, ramp, yoff, lineh}):

| Style | Font | Ramp | yoff | lineh |
|---|---|---|---|---|
| 1 | Font00_7 | weiss | -3 | 0 |
| 2 | Font00_7 | weiss, dark bg first | -3 | 0 |
| 3 | Font00_7 | darkgrey | -3 | 0 |
| 4 | Font00_7 | grey (gold) | -3 | 0 |
| 5 | Font00_7 | black | -3 | 0 |
| 6 | Font00_10 | weiss | -3 | 18 |
| 7 | Font00_10 | black | -3 | 18 |
| 8 / 9 | Tooltip_48 | weiss / black | -12 | 72 |
| 10 | Font00_7 | dark | -3 | 0 |
| 11 | Font00_14 | dark | -3 | 0 |
| 12 | Font00_7 | dark (mouseover bg) | -3 | 0 |
| 13 | Font00_7 | disabled | -3 | 0 |

## 2. Glyph value to colour (VERIFIED in the exe and pixel-exact)
- 0x44760e lazily builds the style's map with `0x483f20(ramp.pcx palette, [0x4bdd18] palette, 0, 255)`. That fills a 256-byte table `map[i] = 0x483a30(pal, &ramp[i])`.
- 0x483a30 is a weighted nearest-colour search:
  - Entries are BGRA.
  - d = (29·|ΔR|)² + (65·|ΔG|)² + (15·|ΔB|)².
  - It scans indices 0..255, including 0.
  - It keeps the first strict minimum and returns at once on d == 0.
- So colour = **palette[ nearest(ramp_pcx.palette[v]) ]**, where v is the glyph pixel value. The ramp PCX's image is ignored; only its 256-entry palette is used.
- Font pixel values are {0, 99, 123, 140, 148, 165, 173, 189, 198, 206, 214, 222, 231, 239, 247, 255}. 0 is transparent.
- Resulting palette indices for those 15 levels, using data_v/gg_system/palette.pcx:
  - weiss: 58, 56, 55, 55, 54, 53, 52, 52, 52, 52, 52, 52, 52, 52, 51. For example v=255 gives index 51 = (207,207,207).
  - grey (gold): 138, 136, 181, 135, 180, 134, 179, 179, 179, 133, 178, 178, 132, 132, 177. The table alternates between two palette families, so it is NOT a smooth ramp. Sampling grey.pcx directly would look visibly wrong.
  - darkgrey: 60, 59, then 58 for every remaining level.
  - black: index 0 for every level. Not checked against a capture.
- All 24 distinct (ramp, v) pairs seen in the captures match exactly.
- Output: use the palette RGB directly. The capture shows 565-quantised values with bit replication, such as (206,207,206) for (207,207,207). That is only because the game ran in a 16-bit mode, so do not quantise.
- GUESSED (empirical only): that [0x4bdd18] is gg_system/palette.pcx. I did not find where that global is written; only three reads are referenced (0x46392a, 0x474151, 0x4744c5). The captures match palette.pcx exactly, and no index the maps chose falls in the ranges where it differs from background_00 (168-175, 192-195).

## 3. Opaque, no blend (VERIFIED)
- The colour of every glyph value is independent of the wood underneath it, and the full-region diff is 0.
- In the exe, the remapped blit case 0x4850bb (dispatch 0x484760 → table 0x485db0/0x485d78; that case writes 4-byte pixels) does `dst = colortable[map[src]]` with a plain `mov`. Value 0 is a skip run.
- I did not separately disassemble the 2-byte-pixel case the 16-bit run used. Opaque there rests on the capture.

## 4. Pen, advance and space (VERIFIED in the exe and capture)
- Each glyph is drawn at (pen_x + hx, pen_y + hy). The rect comes from record +4 {hx, hy, w, h} via 0x48d0f0, 0x48d180.
- **advance = w + 1**. 0x48f0a0 returns record[+8]+1, and 0x487af0 returns rec+4, so [+8] is w.
- Advance ignores hx. No glyph in Font00_7/10/14 has hx ≠ 0, so neither the capture nor the data can test hx; that part rests on the exe alone.
- **Space, tab and '_' advance by the width of 'i' plus 1.** Char table 0x48af0c sends 9, 0x20 and 0x5F to 0x48aec0, which uses advance('i') unless the fixed-pitch field [surf+0x64] is set.
  - Space is 3 px in Font00_7, 2 in Font00_10 and 4 in Font00_14.
  - Space 3 is confirmed on "worked 2 times recently" and "No points available": space 2 or 4 leaves unlit mask pixels.
  - Glyph slot 0 itself is empty (enc 0).
- Characters 1..31 other than tab, LF and CR are skipped. NUL ends the string.
- String width (0x48f0d0) is Σ(w+1) with space/tab as 'i'. It does NOT treat '_' as a space; that is an engine quirk.
- DrawText(style, surf, x, y, text, flag) at 0x44791c draws at pen (x, y + yoff). A nonzero flag right-aligns: x −= width.
- Baseline: the hotspot_y values put the top of capitals at pen_y+4 and x-height letters at pen_y+7, so the baseline is at pen_y+13 for Font00_7.

## 5. Line pitches (four separate rules)
- Embedded "\n" or "\r" (0x48ae9e): x resets to the start, y += font_h + 2 = **10** for Font00_7. A LF right after the newline character is swallowed. font_h = [font+6] = FNT hdr[1] >> 16, read at 0x48f160; it is 8, 10 and 14. Exe only.
- Settler info-line wrapper 0x451e44:
  - It adds a **fixed 12** per line, including wrapped continuations.
  - Wrap limit is panel_w − 20 (192 for mode 1), greedy at spaces or tabs.
  - Continuation lines start at the same x, with leading spaces skipped.
  - Capture: the lines are at y 794, 806 and 818; "mushroom." wraps because 27 + 186 = 213 > 192.
- DrawWrappedText 0x447b55: pitch = (style lineh, or font_h if 0) + 5, which is 13 for style 1. Exe only.
- Listbox rows: **12** in mode 0 (the job list), 14 in mode 1. Text goes at (3, row_y + 1) and is then shifted by yoff, so pen_y = row_top − 2. Capture: rows at 838, 850, … in steps of 12.

## 6. Positions confirmed against the window sprites
I template-matched the window sprites to find their origins: sprite 173 at (1067,810) in orig-74, and sprite 123 at (1708,700) in orig-72. Each string's position relative to its window agrees with r4's coordinates once yoff −3 is applied:

| String | Panel-local draw point | Screen pen |
|---|---|---|
| Trade list row 0 | (18+3, 30+1) | (1088, 838) |
| Name "Herjolf" | (110, 28) | (1818, 725) |
| Trade "[ Druid" | (94, 41) | (1819, 738), "Druid" after the crown |
| Info line "* worked …" | (27, 97) | (1744, 794), "worked" after the bullet |
| "Diplomas:" | (27, 176) | (1735, 873) |
| Diploma row "  * [ Druid" | (27, 188) | "Druid" at (1767, 885) |
| Need labels | (24, 250/270/290/310) | (1732, 947/967/987/1007) |
| "No points available" | (22, 334) | (1730, 1031) |

- The labels are style 1, except "Religion", which is style 3 (darkgrey) and matches.

## Repository
I edited no tracked files. `git status` shows an untracked `src/cultures/viewer_ingame_gui.odin` that none of my tool calls created; I left it alone. All my output is under (scratch analysis, not kept).
