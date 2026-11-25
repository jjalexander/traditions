## Cultures.exe RE: in-game settler window and Change Trade list

I traced the full chain from the B key to the job list click. I also built a mock-up from the recovered coordinates. Its elements land exactly on the insets of the original wooden-board sprites, which supports both the coordinate frame and the convention that a sprite is drawn at origin + signed hotspot. Nothing tracked in the repo was changed (`git status` is clean). All dumps and images are under (scratch analysis, not kept).

**Main finding:** the in-game GUI does not use `gui.cif` or `gui_rahmen`. It uses `data_v\GG_Menu`:
- **Art:** every window is one whole sprite from `data_v\gg_menu\bobs\vg_gui_icons.bmd` (311 sprites). The library is loaded at 0x447336, and `vg_gui_icons_masked.bmd` (its shadow layer) at 0x447345.
- **Fonts and colours:** `data_v\gg_menu\fonts\Font00_7/10/14.fnt` and `Tooltip_48.fnt`, coloured through 256-entry ramps in `data_v\gg_menu\palettes\*.pcx`.
- **Global GUI manager:** pointer at [0x4bd858], built by 0x4471d4. Its methods:
  - DrawIcon(sprite, surface, x, y) = 0x4478fc (uses vg_gui_icons).
  - DrawText(style, surface, x, y, text, flag) = 0x44791c; the printf variant is 0x4479a0.
  - DrawWrappedText = 0x447b55.
  - Fill a rect with a style's background PCX = 0x4476a4 / 0x44764e.
  - Bevel = 0x4476d6; percentage bar = 0x4477f0.
- **Style table:** 0x4b2528, 14 records of 0x1c bytes: {normal, bright and dark background PCX, font, palette ramp, y offset, line height}. Line height 0 means the font's own height.
  - Style 1 = Font00_7 + `weiss.pcx` (grey ramp up to 199,199,199).
  - Style 3 = Font00_7 + `darkgrey.pcx` (up to 102).
  - Style 4 = Font00_7 + `grey.pcx`, which is actually a **gold** ramp ending at (223,198,124).
  - Styles 1–5 have a y offset of -3.
- **Text:** GetText(lib, id) = 0x472c93. lib 0 = ONGAME_MISC, 1 = MISC_2, 2 = HOUSES, 3 = GOODS, 4 = CREATURES, 5 = CREAT_FEEDBACK, 7 = SYSTEM (path table at 0x4b7414).

## Settler (character) window — verified
- **Panel table:** records of 0x38 bytes starting at **0x4b2be8**, laid out {w, h, sprite, viewport flag, mini-view rect, flag, second rect, flag}.
  - The mode is chosen at 0x44cbc7. A single selected creature gives mode 1, or mode 2 if 0x412099/0x412059 fail (probably women and children; not confirmed). 2–5 creatures give mode 3; more than 5 give mode 4. Modes 5–12 are houses, 13 a post, 14 a flag/post.
  - Mode 1: 212x380, sprite **123** (210x377, hotspot 2,2).
  - Mode 2: 212x240, sprite 167. Mode 3: 170x258, sprite 165. Mode 4: 170x258, sprite 166.
- **Position:** bottom-right corner of the screen, at (screenW-w, screenH-h) (0x44cd60). The manual agrees ("bottom right", PDF page 40).
- **Draw path:** 0x44aec9 draws the background sprite at (0,0), then jumps through 0x44b0c2. Mode 1 goes to **0x44d5d7**. Modes 2–4 go to 0x44e22e, 0x44e845 and 0x44eb8e, which I did not analyse.

All mode 1 coordinates below are panel-local:

| Element | Detail | Evidence |
|---|---|---|
| Mini-view (live view of the settler) | Rect (26,24,54,68) inset by 1 → (27,25,52,66) | Created by 0x43f156 at 0x44bc3f |
| Life heart | Sprite 256 + (100−pct)/10 (sprites 256–266, 17x15) at (101,35), tinted with the tribe colour; pct = [cr+0x12a]*100/200 | 0x44d683 |
| Name | (110,28), style 1 | 0x44d755 |
| Trade | (94,41), style 1 | 0x44d776 |
| Education bar | (94,54,51,5) | 0x44d7b8 |
| Status icons | 10 entries in table 0x4a6518 (24-byte records, lit/dark sprite pairs 219/220, 203/204 … 223/224) at x=108+16k, y=71 and 87, five per row | 0x44d89d |
| Info text lines | Start at (27,97), style 1, +12 px per line, wrap at width−20. Texts lib0 109/110/119/122/123 etc. | 0x451e28 / 0x451f7b |
| Diplomas list | Listbox (24,175,160,56): "Diplomas:" (text 115) then one row per certificate (text 116) | 0x44bfdf |
| Needs rows | 4 rows at y=252,272,292,312. Labels Food/Sleep/Entertainment/Religion (texts 382–385, table 0x4b37e8) at (24, y−2), style 1, or style 3 when frozen. Bar (22, y+10, 48, 5). Icons at x=105/123, y+7. Ten bonus pips at x=134+3i, y+5 (sprite 286 filled, 287 empty). "+" buttons (cmds 11034–11037) at (168, 250/270/290/310, 16x18), sprite 117 | 0x44de19–0x44e174 |
| Bonus points | (22,334): "Available: " (lib1 #6) followed by pips, or "No points available" (lib1 #7) | 0x44e17a |
| Close | (w−29, 10, 19x19), sprite 122, cmd 11001, tooltip text 370 | 0x44bcb1 |
| Minimise ("small observe window") | Explicit rect (161,10,19,19), sprite 121 | Button table |
| Bottom icon row | Buttons with flag=0, at (11+20i, h−30, 20x20) | 0x44be21 |
| Label slot | (w−104, h−18, 100, 14) | 0x44be21 |

- **Button table:** 0x4b2f30, records of 0x30 bytes {cmd, text lib, text id, sprite, kind, flag, x, y, w, h, ?, key action}. A second table at 0x4b36b0 is used for houses. Full decode in `buttons.txt` (scratch analysis, not kept).
- **Round buttons:** the flag=1 buttons (for example 11006 "Change profession", sprite **103**) form the right-click **action ring** around the settler (0x44c25b).
  - First ring: radius 50, 40° steps. Later rings: radius +35, 30° steps.
  - Each button is 32x32, placed at (cx + sin(a)·r − 16, cy − cos(a)·r − 16).
- **Icon buttons:** the icon is drawn at the button's centre (w/2, h/2) plus its hotspot. The shadow comes from the masked library. Colours use the remaps `gui_buttons_green/yellow/small/red[_mouseover/_clicked]` (0x4482bd, 0x448212).

## Change Trade (job) list — verified
- **Key path:**
  1. The default bindings table at 0x4b3908 maps action **31 to the 'b' key**. Other settler keys: 'a' 32 assign workplace, 'w' 33 assign home, 'g' 34 go to, 'y' 35 stop, 'o' 23 jump, 'm' 30 minimise, Esc = action 2.
  2. 0x44cac1 matches the pressed key against button field +0x2c of the commands available to the current settler, so B only works when "Change profession" is offered.
  3. That gives cmd **11006**. The jump table at 0x44a054 sends it to 0x44a106, then 0x4408c6 (only for player 0's own settler), then the constructor **0x4418ee** (vtable 0x4a5e20).
- **Window:** 232x270, background sprite **173** (231x267, hotspot 1,0), drawn at 0x43f405.
  - It is placed at **mouse (x−10, y+20)** and pushed back inside the screen (0x43fe6b, 0x48d180, 0x48d1d0).
  - Close button at (w−29, 6, 19x19), sprite 122, flag 0x400.
  - A second button at (w−54, 6, 19x19), sprite 152, flag 0x800. Its purpose is not known.
  - Listbox at **(18,30) size 196x218**, id 0xc350 (0x441a2b).
  - The list is refilled every 1000 ms, and the window closes when the settler is deselected (0x441b66).
- **Fill (0x441bd7):** 0x41299b gives the settler's 13-byte permitted-job bitmask. The code then walks the order table at **0x4b3d68**: 8-byte records {trainee job, master job, indent, flags}, ended by 0xffff. Decoded with names in `joborder.txt` (scratch analysis, not kept).
  - A job gets a row only if the tribe allows it (0x42a5ed) and its bit is set.
  - Row text: if indent > 0, `"  "` + `"     "`×(indent−1) + `"\xa7  "`, followed by the job name (0x435ba9 → NameText row in ONGAME_CREATURES).
  - The order matches the manual's example chain: Woodcutter → Joiner (1) → Spearmaker (2) → Bowmaker (3).
  - Each row is added with AddRow(text, job id, enabled=1, 0, isCurrent = job == [cr+6]) (0x4491bd).
- **Listbox class** (0x448d17, vtable 0x4a621c):
  - Row height 12 in mode 0 (the job list sets mode 0 via 0x449373(0)); mode 1 is 14. Maximum 100 rows. Row records are 16 bytes from +0x8c.
  - Row i covers (0, i·12 + scroll, w', 12), where w' = w−20 when a scrollbar is needed (total height > 218).
  - Text is drawn at (3, row y + 1) in style 1, or **style 4 (gold) for the current trade**. The manual says "gold letters".
  - Hover is a **1-px outline** (0x48a200 is a frame drawn from four 1-px fills) in the palette colour nearest grey (120,120,120). The selected row gets a white outline. Colours are set at 0x463275 via nearest-colour lookup 0x483a00.
  - Scroll arrows are sprites 170/171 at (w−10, 10) and (w−10, h−10), coloured with gui_buttons_yellow. Clicking an arrow or using the wheel scrolls h/3 px (0x448e0f, 0x448dd4).
- **Click mapping:** the hit test 0x44909e finds the hovered row index. On click (0x448e0f) the list sends message 0x40000 to its parent with (0xc350, 1, row data = job id). The handler at 0x441b1d calls 0x42c901(settler, job), destroys the window (0x4921a0) and refreshes (0x435486). Esc closes the window.

## Font glyph numbering — needs attention
In `Font00_7.fnt` the existing `parse_fnt` glyph `code` is the slot, and **character = slot + 32**. I checked this visually:
- Slot 0x21 is 'A'.
- Slot 0x3B is '[', which is drawn as a **crown**. That is why master names start with "[ ", and why the manual mentions a "small crown".
- Slot 0x87 is 0xa7, drawn as **↳** (the indent arrow).
- Slot 0x0A is '*', drawn as a bullet.

## Not resolved
- The `gui_buttons_*` remaps and the tribe remap on the heart: their PCX files are not in the archives. The data is presumably compiled into `data_v\ve_graphics\remaptables\remaptables.cdf`.
- How font pixels map to colours (0x44760e → 0x483f20) and the glyph advance/spacing (0x48f0d0, 0x48af70). The mock-up assumes width+1 and a space of 3.
- [window+0x70] being the window width is inferred (it puts the close buttons top-right in both windows). The base rect is {x,y,w,h} at +4 (0x490940), and 0x48d0d0 builds (x,y,w,h); both checked.
- The meanings of the predicates 0x412059/0x412099/0x41201b, the purpose of flag 0x800, and the palette I used for the contact sheets (`data_v\gg_system\palette.pcx`, my choice, not traced).

## Images and dumps (scratchpad)
- Mock-up of both windows at 2x: (scratch analysis, not kept) (script `compose.py` in the same folder)
- vg_gui_icons sheets: (scratch analysis, not kept), (scratch analysis, not kept), (scratch analysis, not kept), (scratch analysis, not kept), (scratch analysis, not kept)
- Sprite sizes and hotspots: (scratch analysis, not kept) (single sprites in `img\`)
- Font00_7 glyph grid: (scratch analysis, not kept)
- Decoded tables: (scratch analysis, not kept), (scratch analysis, not kept), (scratch analysis, not kept), (scratch analysis, not kept)
- Scripts in the same folder: `d.py` (annotated disassembler), `args.py` (shows the arguments at each call site), `lib.py`/`sal.py` (archive and text decoders), `fontsheet\main.odin` (scratch font probe). (scratch analysis, not kept)
- Manual: the section numbers above come from (scratch analysis, not kept). I cite PDF/printed pages 40 (character window) and 42 (14.4.7.6 Change Trade); the manual's contents list says 52/55. The manual pages contain no screenshot of either window.
