REPORT: Inventory of the art the in-game interface uses (Cultures Build 227, D:/GOG Games/Cultures)

Note on what I touched: I edited no tracked files, and `git status --short` is empty. A grep crash left a stackdump in the worktree root; I deleted it. Images are under (scratch analysis, not kept), which git ignores. Text dumps and scripts are under (scratch analysis, not kept).

WARNING, stale decoder: the scratchpad Python BMD and FNT readers ((scratch analysis, not kept)) ignore the row origin stored in bits 22-31 of each row entry. They also copy the previous row when an entry is 0xFFFFFFFF; per CULTURES_GRAPHICS_FORMAT.md that entry means an empty row. Every sprite whose rows start with transparency comes out left-justified (round buttons render as "D" shapes). Any sheet made with that reader is skewed the same way; this probably includes (scratch analysis, not kept) and (scratch analysis, not kept). I wrote a corrected decoder at (scratch analysis, not kept), and (scratch analysis, not kept) has a corrected FNT version. Every image listed below uses them.

## 1. Archive and data entries (full listing: (scratch analysis, not kept))

**In-game GUI, verified.** These paths appear as strings in the Cultures.exe .data section, and code reads them.

Library load routine (0x4472ce-0x44735a):
- It loops over a 13-record style table at 0x4b2544. Records are 0x1c bytes; the loop bound at 0x447322 is 0x4b26b4.
- Then it loads `data_v\GG_Menu\Bitmaps\colorbar_00.pcx` (push at 0x44732a, stored in [obj+4]).
- Then `data_v\GG_Menu\bobs\vg_gui_icons.bmd` (0x447336, stored in [obj+8]).
- Then `vg_gui_icons_masked.bmd` (0x447345, stored in [obj+0xc]).

Style records. Each is {normal PCX, bright/hover PCX, dark PCX, font, font colour PCX, int, int}; dump with (scratch analysis, not kept) from 0x4b2520.
- Background sets: background_00_{normal, bright, dark}, background_01_{normal, bright or mouseover, dark}, background_02_{normal, bright, dark}.
- Fonts: data_v\GG_Menu\Fonts\Font00_7, Font00_10, Font00_14 and Tooltip_48 .fnt.
- Font colour PCX: GG_Menu\Palettes\weiss, black, grey, darkgrey, dark, disabled .pcx.

The other entries:
- `data_v\gg_menu\bobs\vg_gui_icons.bmd`: 311 slots (47 empty). This is the in-game GUI library.
- `vg_gui_icons_masked.bmd`: 292 slots. It holds encoding-2 shadow masks at the same indices as the buttons (100-122, 131-133, 155-161, 164, 168, 176-187 and others). Hotspots are -14,-14 for 30x30, -8,-8 for 19x19 and -18,-18 for 39x39.
- `data_v\gg_system\palette.pcx`: its palette equals the background_00 PCX palettes except at entries 168-175 and 192-195. Index 0 is transparent. Indices 248-253 are (255,0,255) and 254 is (255,0,127).
- `data_v\gg_menu\bitmaps\background_00*.pcx` (258x227) is a stone/earth texture. Whether it fills button faces is a guess.
- background_01 and background_02 are tiny single-colour swatches (about 16x13) in parchment tones.
- `colorbar_00.pcx` is a 256x128 gradient from red through yellow to white. Its use for the need and progress bars is a guess; loading it with the GUI is verified.

Font colour PCX files (verified to be colour ramps, not button-state palettes):
- weiss ends at (199,199,199); grey ends at (223,198,124), which is gold-like; darkgrey ends at (102,102,102); black is all zero.
- dark and disabled start at the parchment colour (211,211,163), so they are probably for text on parchment (guess).
- grey.pcx is a candidate for the manual's "gold letters" of the current trade (guess).

Remap tables (verified). The exe has the strings gui_buttons_{red, yellow, small, green} and their `_mouseover`/`_clicked` variants at 0x4b1f34 and 0x4b2ab0-0x4b2bac. They are defined in `data_v\ve_graphics\remaptables\remaptables.cdf`/.cif, together with blink_normal, blink_red, blink_green and sign_player00-09.

Other GUI entries:
- Text: `data_v\gg_text\ONGAME_{MISC, MISC_2, CREATURES, GOODS, HOUSES, CREAT_FEEDBACK}_%s.sal` and `SYSTEM_%s.sal` (exe 0x4b74dc-0x4b75bc).
- Cursors: `data_l\MouseNormal.cur`, MousePressed, MouseRight and MouseMH (loose files; exe 0x4b5ff0-0x4b6034).
- `data_v\ve_graphics\bobmanager\creature_info_icons.bmd`: 12 icons of 13x13 (man, food, drink, sleep, idea, religion, work, !, basket, heart, ...). The exe names it at 0x4aa204. It probably holds the in-world need icons above creatures (guess).
- map_overlay_icons(_masked).bmd holds marker icons. landscapedefs.cif references them, and the exe names them at 0x4aa1f0.

Not used in-game:
- `data\gui\*` (gui.cif, layout.cif, gui_rahmen_packed, gui_packed, gui_packed_bobs, viking animations, data\gui\graphics\palettes\*) is the front-end menu. gui_packed_bobs holds the menu cursor and the oval menu buttons.
- `data_v\gg_menu\bobs\fun_rotate.bmd` is the Funatics logo spin.
- `data\fhll_data`, `data_v\fhll_data` and `data_m\c1_txt\c1_fhll` are the help/briefing system: house and trade pictures, text_*.txt. The exe names `data_v\fhll_data\` at 0x4aff34.
- The bobmanager copies of vg_gui_icons.bmd (11,858 bytes), gui_rahmen_packed.bmd and gui_packed_bobs.bmd look like stale or placeholder art. I found no references to them.

## 2. Draw recipe for vg_gui_icons

- Palette: data_v/gg_system/palette.pcx. Treat index 0 and uncovered pixels as transparent.
- Panels, parchments and faces use the plain palette; they turn garbage under a remap.
- Coin buttons must go through a gui_buttons_* remap: colour = palette[remap[index]], as `resolve_sprite_rgb` does in viewer_resources.odin.
- Template match against the original capture (scratch analysis, not kept) (script (scratch analysis, not kept); mean absolute error per channel over covered pixels):

| Sprite | No remap | gui_buttons_yellow | gui_buttons_small | yellow_mouseover |
| --- | --- | --- | --- | --- |
| 186 | 60.5 | 27.8 | 10.2 | 12.3 |
| 280 | 68.5 | 23.3 | 8.1 | not run |
| 122 | 55.3 | 29.4 | 18.3 | not run |
| 152 | 54.8 | 31.1 | 19.6 | not run |

- So `gui_buttons_small` is the measured best for both the 39x39 HUD coins and the 19x19 coins.
- The masked library supplies a drop shadow; per the format doc it darkens the destination (RGB >> 1).

## 3. Sprite candidates (indices into vg_gui_icons.bmd)

Sizes and hotspots for every slot: (scratch analysis, not kept).

**Verified against the capture or exe:**
- HUD round buttons, 39x39: 186 wrench, 187 gears, 188 handshake, 189 chart, 190 ?, 201 flag, 202 globe-?, 280 eye, 281 house/hammer. The glyphs match the left column of (scratch analysis, not kept) and the manual icons p33-p37 (186 and 280 confirmed by template match).
- 230 (170x67): HUD holder for the two round buttons plus the message-filter panel (matches the top-left of s05).
- 310 (399x7): briefing separator line ("o-O-o"), pixel-matched to s05.
- 169 (636x557): parchment of the briefing window. Size is close to the s05 window; probable, not proven.
- Window title-bar coins, 19x19: 152 move (cross arrows) and 122 close (X), matched to s05 near (654,48) and (679,48).
- Character-window function bar, 19x19, matched by glyph to the manual p.41 icons: 143 rename ("xy"), 118 jump to workplace, 119 jump to dwelling, 120 jump to spouse, 232 observe (eye). 121 is minimise (two frames, manual p.40).
- Action menu coins, 30x30, matched to manual p.42-45 icons:
  - p.42: 101 assign workplace; 105 take away workplace; 113 set centre of working area (! in dotted ring); 114 indicate working area (? in dotted ring); **103 Change Trade** (ring of circles); 100 assign dwelling; 104 take away dwelling; 112 look for spouse.
  - p.43-45: 110 go to; 107 boy; 109 girl; 115 sleep; 108 eat; 116 !; 111 build a signpost; 164 clear forest; 155, 158 and 159 trade-post assign/swap; 160 and 161 trade-post clear; 133 stop (hand); 132 attack.
  - Also 289 and 290 (19x19, trading post 1/2) and 153 bell (p.47).

**Guessed (shape, size and manual text, not confirmed):**
- Character window frame and background: two near-identical candidates, unresolved.
  - 162 (297x448, plank panel): top-left open area, two stacked recesses top-right, column recesses left, large recess right, wide bottom recess.
  - 136 (298x447).
  - Manual p.39 says male, female and child windows differ in content, so 134 (209x343), 167 (210x234) and 174 (339x289) may be the other variants.
  - 135 (65x69) is a small recess, possibly the mini-view frame.
  - Other wood panels: 123 (210x377), 124 (205x170), 126 (354x86), 128 (183x56), 148 (247x190), 151 (294x237), 156 (189x367), 163 (293x197), 165 and 166 (168x257), 173 (231x267), 226 (272x276, a table of rows), 231 (255x153).
  - Parchments: 221 (404x380) and 222 (381x216).
  - A bounded static scan of the exe did not tie a panel index to the window code.
- Life-force heart: 256-266 (17x15), 11 fill levels. Manual p.39-40 says the heart is drawn in the tribal colour, so it is probably remapped. 25 (10x9) is a white heart.
- Personal status and bonus objects: bright/dark-grey pairs 203/204, 205/206, 207/208, 209/210, 211/212 (house = dwelling), 213/214 (rings = married), 215/216, 217/218, 219/220, 223/224. Manual p.40: "dark grey" when absent, "lit up" when present.
- Bonus objects or goods: 26-34 (bow, armour, bag, spear, ring, sword+shield, boots, jacket, shirt). Goods icons: 35-66. goods.cif has no icon field, so the index-to-type mapping is unknown.
- Need, characteristic and progress parts:
  - 286 and 287 (4x7, gold/grey) could be the "ten round spots"; 293 (7x7), 294 (5x5), 297 (3x7) and 298 (3x3) are possible too.
  - 137-140 (4x4 and 5x5, green/red) are indicator dots.
  - No bar frame sprite is identified. colorbar_00.pcx is the likely fill gradient.
- "Award bonus point": 117 (+, 11x11). 141 is "-".
- List scroll buttons: 170 and 171 (19x13, up/down triangles; certificate box, p.40), 146 and 147 (9x9, left/right coins), 3-6 (white arrows).
- Checkmark 8 (17x12, as in the s05 filter list). Close glyph 0 (X), minimise glyph 1. Cursors 10 and 11. Move cursor 12 (45x44). 299-308 are walking-legs cursors.
- Faces 238-249 (viking man and woman) and 268-279 (other tribes), each in three moods at two sizes. Manual p.40 says the character window shows a live mini-view, not a portrait, so these are probably diplomacy or briefing art (guess).
- 282 and 285 (large brown X). 191-194 and 292 (50x65 scroll cards: empty, house, swords, cross, handshake).

**Certificate mark, verified:**
- Master trade names in ongame_creatures_eng.sal start with "[ ".
- In every in-game font, glyph slot = byte − 0x20. I checked digits and letters.
- Slot 0x3B ('[') is a crown in Font00_7 (13x10), Font00_10 (15x12), Font00_14 (21x16), Tooltip_48 and data\gui font10.
- So the crown is a font glyph, not a sprite.
- Slot 0x0A ('*') is a dot bullet, used by the "* He is a %s" info lines.
- Slot 0x3D (']') is a pointing hand; 0x5B and 0x5D ('{' and '}') are box glyphs.

**Negatives:**
- No per-trade icon sprites exist. Manual p.42: the Change Trade list is text; the current trade is in gold letters; a small crown marks trades he holds a certificate in.
- No portrait in the character window.

## 4. Text tables

Dumped with row indices to (scratch analysis, not kept).

**`data_v\gg_text\ongame_misc_eng.sal` (429 rows):**
- 104-124: info lines. Most end in a newline and use printf formats: "This is %s", "· %s is %d years old", "He"/"She", "* He is a %s", "* wants to be a %s", "* has nothing to do at the moment", "* has no home", "* is working", "* learns to be a %s", "    (%d%% learnt)", "Diplomas:", "  * %s", "  none", "* is married with %s", "* wants to marry %s", "* would like a child", "* ate %d times recently", "* worked %d times recently", "* has %d children".
- 125-141: action menu, including 133 "Change profession" and 127 "Cancel".
- 279-310: tooltips, including 279 "Jump to viking", 280 "Small observe window", 281 "Rename viking", 282 "Change profession", 297 "Change trade agreement", 302-305 home/spouse jumps, 310 "Observe viking".
- 311 "Available bonus points: %d", 312 "Bonus", 313-316 soldier values, 317 "Partner", 318 "Home", 319 "Workplace".
- 378-385: "Strength", "Endurance", "Rhetoric", "Piety" and "Food", "Sleep", "Entertainment", "Religion".
- 386-394: Man, Woman, Child, Worker, Constructor, Trainee, Carrier, ..., Visitor.
- 0-3: Move, Moves the window, Closes the window, Minimizes the window. 173: OK.

**Other tables:**
- `ongame_misc_2_eng.sal`: 5 "Learns to be a %s (%d%% success)", 6 "Available: ", 7 "No points available", 65 "Partner".
- Trade names: `ongame_creatures_eng.sal`, indexed by NameText (master forms prefixed "[ ").

**Wording mismatch:** the in-game tables say "Change profession" (rows 133 and 282). The manual heading is "Change Trade" (14.4.7.6, p.42).

## 5. Images

All under (scratch analysis, not kept).

- Whole library and ranges: vgi_all_x1.png, vgi_000-099_x4.png, vgi_100-122_x3.png, vgi_129-161_x2.png, vgi_162-220_x2.png, vgi_221-310_x2.png, vgi_small_117-310_x4_plain.png, vgi_small_117-310_x4_small_remap.png, vgi_310_x3.png.
- Candidates: cand_panels_x1.png, cand_small_plain_x4.png, cand_coins_small_remap_x4.png, cand_coins_action_yellow_x3.png.
- remap/: each gui_buttons_* remap over 100-125 and 186-202, plus compare_100-125.png.
- pcx/: background_00/01/02 variants, colorbar_00, font colour PCX files, gg_system palette.
- fonts/: font00_10.png and font00_14.png (crown at slot 0x3B).
- bobmanager/: creature_info_icons, map_overlay_icons, and the stale gui copies.
- Others: gui_packed_bobs_x4.png, gui_packed_x3.png, fun_rotate_x1.png.

Scratch evidence in (scratch analysis, not kept):
- s05_buttons_zoom.png, s05_sep.png, captures_montage.png.
- vgi_meta_all.txt and remaptables.txt.

## 6. Tools (scratch only)

All in (scratch analysis, not kept):
- sheet.py: contact sheet. Options `--mask`, `--remap NAME`, `--list`, `--small`, `--bg`.
- bmd2.py: corrected BMD decoder.
- fntsheet.py: font glyph sheet with row origin honoured.
- tmatch.py: template match against a capture.
- saldump.py: text-table dump.
- exestr.py, xref.py, dwords.py, disasm_range.py, immscan.py: exe strings, cross-references, table dumps and disassembly.

PIL and capstone load only with `python -P`; under `python -I` they are not found.

Open items: which panel is the character window (162 or 136), the bar sprites or fill, the heart colour remap, and the goods index mapping. A runtime capture of the character window and the Change Trade list would settle them.
