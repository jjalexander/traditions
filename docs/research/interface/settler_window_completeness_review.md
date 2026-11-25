## Completeness review: original character window and Change Trade list (Cultures Build 227)

I edited no tracked files. My scratch scripts are in (scratch analysis, not kept) (spot.py, fontpx.py, fnthist.py). Each was run with `python -P` against D:/GOG Games/Cultures/Cultures.exe and the data_l/*.lib archives.

### 1. Claims I checked myself in the exe and data

**Panel table at 0x4b2be8 (0x38-byte records).**
- Record 0 is a dummy (100,100,-1), so the record index equals the mode. My spot.py output labels the records one too high; read correctly, they confirm the exe report.
- Mode 1 = 212x380, sprite 123, mini-view (26,24,54,68).
- Mode 2 = 212x240, sprite 167, mini-view (26,25,54,60).
- Mode 3 = 170x258, sprite 165. Mode 4 = 170x258, sprite 166.
- Indices 5-12 use sprites 134/134/136/156/162/162/134/134 (300x450 or 212x344 building windows with a second "people" rect). Index 13 is sprite 226 and index 14 is sprite 231.
- **This settles the assets report's "162 or 136" question: neither is the character window. Both are building panels. The man's window is sprite 123 (210x377, hotspot +2,+2).**

**Change Trade window constructor 0x4418ee.**
- Size: push 0xe8/0x10e = 232x270.
- Sprite 0x7a (122, close) at x = w-0x1d (29). Sprite 0x98 (152) at x = w-0x36 (54).
- Listbox at push 0x12,0x1e,0xc4,0xda = (18,30,196,218), id 0xc350.
- Exact match with the exe report.

**Sprite 152 is the move button. This settles the exe report's "flag 0x800, purpose unknown".**
- Assets template-matched 152 to the move coin in (scratch analysis, not kept).
- Manual 14.2.1 (p.32) says every window has close plus move at top right.
- In s05 the two coins are 25 px apart, which equals 54-29.

**Button remap rule. New finding, verified.**
- 0x448212(arg) picks the remap family:
  - 0: plain palette, no remap
  - 1: gui_buttons_red
  - 2: gui_buttons_yellow
  - 5: gui_buttons_small
  - anything else: gui_buttons_green
- Each family has _mouseover and _clicked variants. Names resolve through [0x4bcac0] (0x4078ac). Tables are at [[0x4bcac0]+0x70][idx*40]+4.
- The draw routine 0x4482bd:
  - first draws the shadow from vg_gui_icons_masked ([mgr+0xc]) via 0x487bc0 with table [0x4bcf90]+4, at button centre (w/2,h/2);
  - then draws the icon with remap mode 1 (0x487b60).
  - It uses _clicked when state ([btn+0x14]) == 2, _mouseover when bit 15 of [btn+0x18] is set, and the normal remap otherwise.
- Call sites:
  - Change Trade close and move: push 5, so small (0x4419ce, 0x441a1e).
  - Settler close and minimise: push 5, so small (0x44bcf7, 0x44bda5).
  - Settler buttons from the table: push [edi+0x10], the button record's "kind" field. I confirmed edi is the record base: [edi]=cmd, +0xc=sprite, +0x18..+0x24=rect (0x44bf13-0x44bf52).
- So, from buttons.txt (scratch analysis, not kept):
  - kind 1, red: go to, sleep, eat, stop, aggressive, defensive, follow scout.
  - kind 2, yellow: Change profession (103), assign/detach workplace, work centre and range, build house/post, clear forest, trade posts.
  - kind 3, green: assign/detach home, search spouse, boy, girl.
  - kind 5, small: function bar 125/143/118/119/120/232, minimise 121, the "+" buttons 117.
- This agrees with assets' measurement that gui_buttons_small fits the 19x19 and 39x39 coins best. It corrects the assets sheet `cand_coins_action_yellow_x3.png` (scratch analysis, not kept), which assumes every action coin is yellow.
- gui_buttons_yellow has exactly one other reference, at 0x448d8c inside the listbox class. That supports the exe report's yellow scroll arrows 170/171.

**Life heart at 0x44d620-0x44d683.**
- sprite = 0x100 + (100 - life*100/200)/10, drawn at (101,35) with draw mode 1 (remapped).
- The remap is [[0x4bcac0]+0x70][0x42a3a5(creature byte +3)*40]+4, i.e. a per-player or per-tribe remap table.
- **Which remap name 0x42a3a5 yields is not traced.** Candidates are the sign_player00-09 entries in remaptables.cdf; that is a guess.

**Education bar at 0x44d776-0x44d88c. This adds to the exe report.**
- It is skipped entirely when bit 7 of [x+0x18e] is set (meaning not traced).
- Otherwise it draws a bevel (0x4476d6), then:
  - If the current job has a next job ([job+0x188] != 0xffff): it fills (94,54,51,5) with style 2's background texture (background_00_dark.pcx, 0x4476a4) and draws the percent bar 0x4477f0 with pct [..+0x148].
  - It also registers a hover text over (94,41,100,18) using lib1 #5, "Learns to be a %s (%d%% success)".
  - If there is no next job (master), it solid-fills the rect with the colour from 0x463906 (0x48a0d0). That fits the manual's "completely filled in green", but the colour itself is not traced.

**Percent bar 0x4477f0. Verified mechanism.**
- It fills pct% of the rect width one column at a time.
- Column i gets colour index min(255, (i*100/w)*255/100), taken from [mgr+4]. That is colorbar_00.pcx, loaded at 0x44732a.
- colorbar_00.pcx is 256x128 with pixel value = column. Its palette runs (156,1,0) red → (219,180,8) yellow → (255,254,181) cream.
- So the bar is a fixed left-to-right gradient that gets cut off, not a single colour. A short (low) need bar shows only red, which matches the manual's "red area". It is drawn over a background_00_dark texture fill.

**Change Trade fill 0x441bd7.**
- It runs only if 0x412059 and 0x412099 are both true. These are the same predicates that choose mode 1, so they probably mean "working man"; the meaning is a guess. Women and children get an empty list.
- It walks 0x4b3d68 and checks **both** words of each record, trainee job and master job ([ebp-0xc]=2, +2 per step).
- One record can therefore produce two rows, "Woodcutter" and "[ Woodcutter", with the same indent. Whether 0x41299b ever sets both bits for the same record is not traced.
- Indent strings: "  " (0x4b1e6c), plus "     " × (indent−1) (0x4b1e64), plus "\xa7  " (0x4b1e60), followed by the name from 0x435ba9.
- Current row: job == [cr+6], passed as isCurrent to AddRow 0x4491bd.

**Key bindings at 0x4b3908.**
- 30 'm', 31 'b', 32 'a', 33 'w', 34 'g', 35 'y'.
- 23 is 'o'. The space bar is bound to action 29 (the exe report did not list that one).
- Button key fields: 11006 → 31, 11039 → 30. Verified.

**Style table.**
- "13 records at 0x4b2544" (assets) and "14 at 0x4b2528" (exe) are the same table; record 0 is null. No contradiction.
- Style 1 = Font00_7 + weiss. Style 2 = Font00_7 + weiss with the dark background first. Style 3 = darkgrey. Style 4 = grey.pcx, a gold ramp ending at (223,198,124). Style 5 = black.
- Style 6 = Font00_10. Style 8 = Tooltip_48. Styles 10-13 use parchment backgrounds with dark or disabled ramps.
- Font00_7 and Font00_10 styles have y offset -3. Tooltip_48 has -12.

**Fonts.**
- In Font00_7, glyph pixel values are 15 intensity levels from 99 to 255. The colour PCX files carry 256-entry ramps (weiss 0 → 199 grey; grey 0 → (223,198,124) gold; dark and disabled run from parchment (211,211,163) at 0 to dark at 255).
- My inference is colour = ramp.palette[glyph value]. The mapping routine 0x44760e→0x483f20 is not traced, so blending with the destination is not ruled out.
- Glyph hotspot_y is the top offset in the line: 'A' 9x9 hy 4, 'a' 5x6 hy 7, so the baseline is at 13.
- Slot = char−0x20 is confirmed: 0x3B '[' is the crown (13x10), 0x87 (char 0xA7) is ↳, 0x0A '*' is a bullet, 0x04 '$' is the rings glyph (font00_7_grid.png, scratch analysis, not kept).
- Slot 0 (space) is 0 px wide. The space width therefore comes from a rule, not a glyph.
  - The engine helper uses 'i' (slot 0x49, 2 px wide, so advance 3), which matches the mock-up's assumption.
  - Neither is traced against 0x48f0d0 or 0x48af70.

**Engine.**
- `find_gui_bmd` and `find_gui_fnt` read only data.lib under a "data/" prefix (semantic_checks.odin:160-211), so they cannot reach data_v.lib.
- `render_asset_bytes` (viewer_resources.odin:88) does read assets.visuals (data_v).
- The identity palette is already data_v/gg_system/palette.pcx (viewer_resources.odin:9). The CDF remaps, gui_buttons_* included, are already loaded from REMAP_DATA_PATH. `draw_sprite` adds the hotspot, which is the rule this GUI needs.
- `load_sprite_texture` parses the whole 1.8 MB BMD on every call, so it needs a cached `upload_bmd_textures` set.

### 2. Contradictions and corrections between the reports

1. **Character window art.** Assets guessed 162 or 136. Exe says 123, and the table bytes confirm 123; 162 and 136 are building windows. Assets' "134/167/174 are variants" is partly right: 167 is mode 2, while 134 is a building window and 174 is not in this table.
2. **Button labels.**
   - Assets put "133 stop (hand), 132 attack, 116 !". The exe table strings say 116 "Stop!" (key 'y'), 132 "Aggressive mode", 133 "Defensive mode".
   - Assets "155/158/159 assign/swap": 155 is "Change trade agreement", 158 and 159 are first and second trade post.
   - Sprite 125 "Jump to viking" is missing from assets.
   - The exe table wins on all of these.
3. **Coin remap.** Assets treated action coins as yellow; it depends on the button kind (section 1).
4. **"Remap PCX files are not in the archives."** The exe report's worry does not matter: assets read the tables out of remaptables.cdf, and the engine's Cdf_Remaps already loads them.
5. **The engine report's recipe (data/gui layouts, rahmen boards 43-48, fixing the layout hotspot sign) does not apply to the in-game GUI.** Its useful parts are the archive and texture-path facts, the listbox row-offset bug (menu code only), and where the game frame can be drawn over.
6. **Status of the exe report.** It says "verified", but it was read from code. No runtime capture of either window exists: the s01-s06, g01 and now captures show only the HUD and the briefing. The manual has no screenshot of either window (manual report, checked by eye). The only visual cross-check is the mock-up's insets lining up with sprite 123 and sprite 173.
7. **The mock-up is a layout check only.**
   - Its list content does not follow joborder.txt (scratch analysis, not kept): it indents Clay-worker under Carrier and Fisherman under Huntsman, but both have indent 0 in the table.
   - Its coins and heart are drawn without remaps.
8. **Stale decoder.** The assets report warns about (scratch analysis, not kept). The exe mock-up sprites ((scratch analysis, not kept)) render correctly, so they did not come from that path. (scratch analysis, not kept) may still be skewed; I did not check it.
9. **Manual wording.** The manual's "crown next to them" is a '[' glyph *before* the name. The game text says "Change profession"; the manual heading says "Change Trade". The key is B per manual p.52 and the exe.

### 3. Still unknown, ranked by how much it blocks a faithful drawing

1. **Text colouring and spacing (largest).** The glyph-value→ramp mapping and any blend, the inter-glyph advance, and the space width are all untraced (0x44760e, 0x483f20, 0x48f0d0, 0x48af70). A cheap check: compare Font00_7/10 against the s05 button labels ("To the top" and others). Those use the parchment styles, so they would test the dark ramp and the advance rule.
2. **Heart remap name** (0x42a3a5 → remap index).
3. **Exact shadow operation** (0x487bc0 with [0x4bcf90]+4). The format doc says darken, RGB>>1, but that is not traced here. Offset: the mask hotspot is 2 px less than the icon's (-14 vs -16, -8 vs -10), so the shadow shifts +2,+2.
4. **Which icons go in each needs row** (x=105/123).
   - My inference: status table 0x4a6518 field 2 is a need bitmask (1 food, 2 sleep, 4 conversation, 8 religion). The non-goods entries 203/204, 211/212 and 213/214 have field 5 = 255; the other seven have goods ids 26, 12, 13, 16, 18, 17, 25.
   - That matches manual 11.8: three status flags plus seven bonus objects. Which flag (workplace or dwelling) goes with which sprite pair is not traced.
5. **Master bar colour** (0x463906) and the meaning of the bit-7 skip.
6. **Which info lines appear, and when** (0x451e28 and 0x451f7b; texts lib0 104-124). Also the diplomas listbox row mode (12 or 14 px) and its arrows.
7. **Modes 2-4 draw paths** (0x44e22e, 0x44e845, 0x44eb8e), which cover women and children (guess) and multiple selection.
8. **Mini-view**: a live render at 52x66 inside (27,25). The camera zoom and centring are not traced (0x43f156).
9. **Tooltip drawing** for buttons and hover rects (Tooltip_48 / style 8, placement).
10. **The label slot** (w-104, h-18, 100, 14) and the hover rect (94,28,14,14) next to the name; both purposes unknown.
11. **Hover and selection outline colours** in the list (nearest to (120,120,120) and white, per the exe report). I did not check these.

### 4. Most likely recipe (confidence in brackets)

**Assets [high]**
- Art: data_v\gg_menu\bobs\vg_gui_icons.bmd. Shadows: vg_gui_icons_masked.bmd at the same index.
- Palette: data_v\gg_system\palette.pcx, index 0 transparent.
- Sprite placement: origin + signed hotspot.
- Load through render_asset_bytes and a cached Bmd_Textures, not gui.cif or find_gui_bmd.

**Character window, man / mode 1 [high for layout, read from code]**
- 212x380 at (screenW-212, screenH-380). In our engine that means the bottom-right of the visible 800x600 layer.
- Background: sprite 123 at (0,0) plus hotspot (2,2), plain palette.
- Mini-view: inside (27,25,52,66).
- Heart: sprite 256 + (100-pct)/10 at (101,35), with a tribe remap [medium].
- Name: style 1 at (110,28). Trade: style 1 at (94,41).
- Education bar (94,54,51,5) [high for the mechanism]: bevel, background_00_dark fill, then a colorbar_00 gradient cut at pct. A master gets a solid fill instead (green per the manual [medium]).
- Status icons: table 0x4a6518, lit/dark sprite pairs at x=108+16k, y=71/87, five per row.
- Info lines: from (27,97), style 1, 12 px per line, wrapped at w-20.
- Diplomas listbox: (24,175,160,56).
- Needs rows, y = 252/272/292/312:
  - label: style 1 at (24,y-2), or style 3 when frozen;
  - bar: (22,y+10,48,5), colorbar gradient;
  - icons: at x=105/123;
  - pips: 286 (filled) / 287 (empty) at x=134+3i, y+5;
  - "+" button: sprite 117 in (168,y-2,16,18), small remap.
- Bonus points: "Available: " plus pips, or "No points available", at (22,334).
- Close 122 at (w-29,10) and minimise 121 at (161,10), both 19x19, small remap.
- Function bar: the applicable buttons in table order (125, 143, 118, 119, 120, 232) at (11+20i, h-30, 20x20), small remap.

**Change Trade list [high for layout and behaviour; medium for text rendering]**
- 232x270 placed at mouse (x-10, y+20), clamped to the screen.
- Background: sprite 173 + hotspot (1,0).
- Move 152 at (w-54,6) and close 122 at (w-29,6), small remap.
- Listbox: (18,30,196,218), 12 px rows, text at (3, rowY+1) with the -3 style offset.
  - Style 1 is grey-white; style 4 (gold) is used for the current job.
  - Hover gets a 1-px grey outline; the selected row gets a white outline.
  - When rows exceed 218 px: a scrollbar, scroll arrows 170/171 at (w-10,10) and (w-10,h-10) with the yellow remap, and wheel or arrow steps of h/3.
- Rows: walk 0x4b3d68, testing the trainee then the master word; a row appears if the tribe allows it and its bit is set.
  - Text: indent prefix + "\xa7  " (↳) + the name; master names already begin with "[ " (the crown glyph).
- Behaviour: refill every 1000 ms. A click calls set-job (0x42c901), closes the window and refreshes. Esc closes. The window also closes when the settler is deselected.
- Font: Font00_7 with colour = ramp[glyph value] [medium], advance width+1 with a 3-px space [low-medium].

### 5. Images to view
- Exe mock-up (layout check only; colours and list content not faithful): (scratch analysis, not kept)
- Font00_7 glyph grid: (scratch analysis, not kept)
- Remap comparison: (scratch analysis, not kept)
- Original in-game capture (briefing; shows the move and close coins): (scratch analysis, not kept)
- Capture overview: (scratch analysis, not kept)
- Decoded tables: (scratch analysis, not kept) and (scratch analysis, not kept)
