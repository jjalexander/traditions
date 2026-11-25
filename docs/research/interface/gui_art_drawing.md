REPORT: How the engine draws original GUI art, and what in-game windows can reuse

I edited no tracked files. Everything I produced is in the scratchpad (S = scratchpad directory, scratch analysis, not kept).

## Headline findings (they change the task's assumptions)

1. **FNT text is never drawn.** All GUI text goes through raylib's default font.
   - `draw_gui_text`, `gui_text_placement`, `gui_text_lines`, `draw_gui_text_outline`, `draw_gui_label_wrapped` and `draw_gui_wrapped_text` all call `rl.GetFontDefault()` (viewer_gui.odin:808-914, 1138-1197).
   - Colours are hardcoded RGB picked by a substring of the style name, not the style palette (`gui_text_colors`, viewer_gui.odin:784-798).
   - `Gui_View.fonts` (viewer_gui.odin:102) is never filled. `gui_named_font` (:739) has no callers. `find_gui_fnt` (semantic_checks.odin:199) is called only by the `--check` path (semantic_checks.odin:255).
   - The comment at viewer_gui.odin:746-750 says so too: original FNT glyph shapes are not reproduced.

2. **The "nine-part" layouts are three-part strips in the installed data.**
   - In data/gui/layout.cif every sprite-backed part is in the top row only (BOB_UP_LEFT/CENTER/RIGHT). No BOB_MIDDLE_* or BOB_DOWN_* part has a sprite: 20 layouts x 3 = the 60 full parts.
   - Text dump of the layouts: S/layout_cif.txt (scratch analysis, not kept)
   - Only one artwork layout is used by any control: `Papyrus16_Big_Long`, on three multiplayer GUI_INPUTs (gui.cif "MP Player Name", "MP Connect TCP/IP", "MP Connect Modem"). Text dump: S/gui_cif.txt (scratch analysis, not kept)
   - "Box" and "Big Box" are also REMAPTABLESET names, but no control uses either as a layout or a style.
   - So the stock layouts cannot frame a multi-row window. A Big Box drawn taller than 185 px leaves its body unfilled.

3. **Everything hangs off `Gui_View`.** It stays loaded during the game session: it is created when GUI mode is entered (viewer.odin:581-583) and destroyed only at exit (:1165). Its sprite, palette and texture caches can therefore be reused in-game.

## 1. Loading BMD sprites (gui_rahmen_packed.bmd and other libraries)

- **Main entry: `gui_graphic(view, assets, library, sprite, style, state := 0) -> (index, ok)`** (viewer_gui.odin:546-572).
  - Results are cached in `view.graphics` (`Gui_Graphic`, :36-48: texture, hotspot, width, height, state).
  - The library is decoded once into `view.libraries` through `find_gui_bmd(&assets.data, &view.libraries, library)` (semantic_checks.odin:167-183). It reads only data.lib (`assets.data`) and prefixes `data/` (`gui_archive_path`, semantic_checks.odin:160).
  - Pixels go through `upload_palette_pixels` (viewer_gui.odin:525-537), which applies `gui_palette_pixel` (ui.odin:81-84): index 0 is transparent, every other index is `palette[value]`, opaque.
  - Failures increment `view.unresolved`.
- **Limits:**
  - BMD libraries outside data.lib (data_v.lib, data_m.lib) are not reachable through this path.
  - The palette must be named by a style declared in gui.cif. No call takes a raw palette path.
  - Workaround for arbitrary art: the creature/landscape path `load_sprite_texture` / `sprite_rgba` / `upload_sprite` (viewer_resources.odin:208-274) resolves through the CDF remaps and identity palette, with any archive via `render_asset_bytes` (:88).
- **Low-level readers:** `parse_bmd` (graphics.odin:255) gives `Bmd_File.sprites` (`Sprite`: width, height, signed `hotspot_x`/`hotspot_y`, indexed pixels; :117-149). `parse_pcx` (:34), `parse_bmp` (bmp.odin:31), `upload_rgba` (viewer_resources.odin:108; it flushes the batch before uploading), `upload_pcx` (:135).
- **gui_rahmen_packed.bmd facts:** 461 sprites (0-460).
  - Layout caps and centres: 83/84 are 20x40 (hotspot 0,1); 85 is 400x42; 86 is 207x42; 87 is 79x43; 88/89 are 41x41.
  - 90/91 are 10x22 (hotspot 0,1); 92 is 400x24; 93 is 207x24; 94 is 79x25; 95/96 are 41x23.
  - Box: 43 (50x77), 44 (165x99), 45 (50x79, hotspot 0,1). Big Box: 46 (50x167, hotspot 0,13), 47 (263x185), 48 (50x179, hotspot 0,5).
  - Name Text Box: 56-58. Ping Text Box: 61-63.
  - Scrollbar track 39 is 7x319 (hotspot -3,-160); thumb 40 is 6x150 (hotspot -3,-75). MapBox board 22 is 215x196. Sprite 54 is 464x124 (hotspot -232,-63).
  - Full list: S/rahmen/list.txt, with per-sprite PPMs in S/rahmen/ (Default_Grey80 palette). (scratch analysis, not kept)
- **Unreferenced libraries:** data.lib also holds `data\gui\gui_packed_bobs.bmd` and `data\gui\graphics\gui_packed.bmd`, and gui.cif references neither. They are candidates for in-game GUI art (not examined). They load through `find_gui_bmd` as-is.

## 2. Style palettes and remaps

- **Lookup:** `gui_style_path` / `gui_style_path_at(gui, name, state)` (viewer_gui.odin:428-466) find the REMAPTABLESET or PALETTESET record by name. The record index equals the control state, falling back to the first record.
- **Caching:** `gui_cached_palette(view, assets, style, state)` (viewer_gui.odin:468-502) loads that PCX (or 8-bit BMP) palette into `view.palettes`.
  - The PCX palette is used directly as the colour table. The executable evidence (0x485452-0x48547f, 0x483b90, 0x485554) is in the code comment and in CULTURES_UI_FORMAT.md "Style palettes resolve pixels directly".
  - `gui_palette_remap` (ui.odin:86, the 15/65/29 weighted nearest-colour table) exists for 8-bit targets only and the renderer does not use it.
- **Example records:** `Default` = Grey80, White, Orange, Orange, Grey, White, Grey80. `Font White/Orange/Red/...` are five identical records each. `Font Outline` = Black_Invers, Red_Invers, Yellow_Invers, ...
- **Per-state palettes are unverified.** Mapping state 1 to hover and 2 to pressed is code behaviour only. CULTURES_UI_FORMAT.md asserts it in "Bitmap-button states", but its "Remaining unknowns" list and ui.odin:247-248 say palette selection is not established.

## 3. Drawing a GUI_LAYOUT at a rectangle

- **`draw_gui_layout(view, assets, field, rectangle, scale, style)`** (viewer_gui.odin:923-979).
  - Takes a `^Definition_Field` and reads the layout name from `field.args[1]`. An in-game caller needs either a variant that takes a layout name (`find_gui_layout`, :916) or a synthesized `Definition_Field` (cif_text.odin:15: `key`, `args: [dynamic]string`).
  - Column widths come from parts 0 and 2; row heights from parts 0 and 6. Part 6 is sprite-less, so its height stays the parser default of -1. That is harmless only because rows 1 and 2 never carry sprites.
  - Stretching: nothing is scaled except by the global `scale`. Only centre axes repeat (`gui_layout_tile_axes`, ui.odin:71). The centre column tiles horizontally, and the last tile is clipped by shrinking the source rectangle (:965-977), not stretched.
  - Corners and the top row never repeat vertically. If the rectangle is narrower than left + right, the centre is skipped.
  - Always drawn with state 0, so the frame does not react to hover.
  - Ignored: the fifth "extra" argument (`Layout_Part.extra`, ui.odin:37), the Headline `BOB_UP_LEFT 8` text inset (`gui_layout_text_inset`, ui.odin:62; computed and discarded at viewer_gui.odin:1343-1352), and the declared height beyond the sprite height.
- **Hotspot sign.** `draw_gui_layout` subtracts the hotspot (`anchor = x - hotspot`, :962-963). `draw_gui_graphic(center=true)` (:703) and `draw_sprite` (viewer_resources.odin:328, which cites the original drawer at 0x48d180) add it.
  - Inference from the data, not checked against the original: adding fits better.
  - 83/84 (40 high, hotspot y 1) sit centred on 85 (42 high) when the hotspot is added (y+1..y+41). Subtracting gives y-1..y+39. 90/91 versus 92 behave the same way.
  - Big Box 46 (y 13) and 48 (y 5) stay inside the declared 185 when added, and poke above the top when subtracted.
  - Fix this before relying on the drawer.
- **Box frames with real palettes:** S/rahmen_box_sheet.png (sprites 43-45 with Palette_Box.pcx, 46-48 with Palette_BigBox.pcx, drawn 2x). Outline caps and the scrollbar with Default_Grey80: S/rahmen_frames_sheet.png, sprite positions in S/rahmen_frames_sheet.txt. (all scratch analysis, not kept) In both sheets magenta is palette index 0 (the probe's write_ppm marks it), which the engine treats as transparent. The Papyrus layout sprites are thin outlines around a transparent interior.

## 4. Text with FNT fonts and style palettes

- **What exists:**
  - `parse_fnt` (graphics.odin:485-633) gives `Fnt_File` with `line_height`, `glyphs[]` (`Font_Glyph`: width, height, signed hotspot, indexed pixels; :466-483). `font_glyph(font, code)` is at :644.
  - Font path mapping: `gui_papyrus_font_path` (semantic_checks.odin:188) maps "PapyrusNN" to data/gui/graphics/fonts/fontNN.fnt. `Gui_Layout.font` holds the declared FNT path.
  - Test-only metric helpers in ui.odin:
    - `gui_char_slot` (:76): slot = char - 32.
    - `gui_text_glyph_slot` (:124): space and tab use slot 0x49 ('i').
    - `gui_font_advance` (:129): glyph width + 1.
    - `gui_font_text_width` (:135): starts at 1.
    - `gui_text_outline_offset` (:143): four one-pixel passes (-1,0), (0,-1), (1,0), (0,1), then the normal pass.
    - `gui_text_outline_style` (:155): GUI_FIELD and GUI_BUTTON outline flag and its style, e.g. "Font Outline".
  - Unit tests: ui_test.odin:305-330.
- **Unverified:** the char-to-slot rule and glyph-value-to-colour mapping. CULTURES_GRAPHICS_FORMAT.md:183-185 says both "still require text/UI comparison". Glyph hotspot use for the baseline is also unestablished.
- **What a real FNT text drawer needs:**
  - Fill `view.fonts` through `find_gui_fnt(&assets.data, &view.fonts, layout.font)`.
  - Upload each glyph's pixels once per style palette with `upload_palette_pixels` and a `Font <colour>` palette from `gui_cached_palette`. Cache by (font, glyph, style).
  - Lay out with `gui_font_advance`.
  - Draw the outline as four offset passes in the outline style's palette (`Font Outline` record), then the fill.
  - The current outline drawer does eight passes (viewer_gui.odin:904-914), not the original four.

## 5. Bitmap buttons with hover and pressed states

- **Inside `draw_gui_control`** (viewer_gui.odin:1283-1307):
  - `gui_control_state_for_pointer(rect, pointer, forced, pressed)` (ui.odin:269-274) returns 0 normal, 1 hover, 2 pressed.
  - `gui_bitmap_button_sprite(field, state)` (ui.odin:252) picks the sprite from `args[10+state]`.
  - The library comes from the BOBMANAGER section (GUI\Graphics\GUI_Rahmen_Packed.bmd).
  - `gui_graphic(..., graphics_style, state)` supplies the per-state palette, and `draw_gui_graphic_fitted` (:730) centres it in the rectangle.
- **Pressed tracking:** `view.press_id`. Actions fire on release inside the same control: `gui_menu_input` (:1445-1497) with `gui_control_action_id` (menu_flow.odin:172; `args[9]`).
- **GUI_BUTTON text:** on hover only the outline turns red, `GUI_HOVER_OUTLINE` 126,0,0 (:340, :1357-1362).
- **Pointer state lives on the view:** `view.pointer` in layer coordinates, `pointer_enabled`, `pointer_down`, `pointer_fixed`, `control_state` (forced). These are updated only in GUI mode (viewer.odin:597-607, :707-711) and in `draw_gui_view` (viewer_gui.odin:1556-1561). Game mode would have to set them.

## 6. List boxes with rows and scrolling

- **`draw_gui_listbox_rows`** (viewer_gui.odin:1021-1067) is hard-wired to `view.scenarios` and `Gui_Row_Filter`.
  - Row pitch comes from `field.args[10]`, default 30; the first row is offset 3 px.
  - Selected rows use "Font Orange", others "Font White"; the hovered row gets the red outline. All of it is raylib-font text.
  - Scrolling only keeps the selection visible (`gui_listbox_first_row`, :1114). There is no wheel or drag.
- **Scrollbar:** `draw_gui_listbox_scrollbar` (:1201-1229) draws sprites 39 and 40, 17 px right of the box.
  - It is draw-only. The thumb length is stretched by `DrawTexturePro`, and the sprites' hotspots (-3,-160 / -3,-75) are ignored.
- **Hit test:** `gui_listbox_row_at_pointer` (:1122-1133).
- **Pre-existing bug (confirmed by reading):** that hit test returns a row index measured from the box top without adding `first_row`.
  - Callers treat it as an absolute row: the hover compare at :1061 (`hovered == first_row + i`), selection at :1464-1465, and the tooltip at :1331-1332 (`listbox_rows[index]`).
  - Hover, click and tooltip land on the wrong row whenever the list is scrolled (more rows than fit).
- **Better scroll logic already exists:** for the job list, `job_menu_layout`, `job_menu_row_at`, `job_menu_row_centre` and the wheel handling in `viewer_jobs_pointer` (viewer_jobs.odin:486-515, 663-692) are a sounder base. Keep that logic and swap the drawing for sprites and FNT text.

## 7. Hit-testing

- Menu controls: `gui_menu_control_at` (viewer_gui.odin:1397-1415) tests the pointer, already mapped into layer space, against declared rectangles, topmost first. It requires `args` of length 12 or more and an action id.
- Pointer mapping for the menu layer: viewer_gui.odin:1560. Pointer mapping for the mission layer: `game_pointer_to_layer` (viewer.odin:1085-1092). It clamps to the layer, so it cannot tell "outside the window" from "at the edge".

## 8. What drawing these over the game-session mission layer would need

- **Current game frame** (viewer.odin:1686-1714):
  - The mission is drawn into `viewer.game_layer`, sized from `game_view_size` (:188) = the GUI RESOLUTION, normally 800x600, with BILINEAR filtering.
  - `draw_job_markers` runs at :1703. The batch is flushed at :1706 and the layer ended at :1707, followed by `resume_frame_target()` (:1101).
  - The layer is blitted with `aspect_cover_rect` (cover, crops; :158). `draw_viewer_jobs` then draws in window space (:1714; viewer_jobs.odin:1030).
  - Input order: `viewer_game_pointer` (viewer.odin:655, 889) asks `viewer_jobs_pointer` first, and the result `over_jobs` keeps clicks and the wheel off the map.
- **Option A, draw in layer space** (1:1 with the original 800x600 GUI; the menus do the same):
  - Call the GUI draw procs between viewer.odin:1703 and :1706 with scale 1, before the existing `rlgl.DrawRenderBatchActive()`.
  - Cover-blitting crops the layer on non-4:3 windows (1920x1080 loses about 75 layer px top and bottom). Anchor windows inside `game_visible_layer(...)` (viewer.odin:169) and hit-test with `game_pointer_to_layer`.
  - The layer filter is BILINEAR, so GUI art is filtered when upscaled, the same as the menus (viewer_gui.odin:1546).
- **Option B, draw in window space:** where the job panels are now, passing an integer or window scale. All viewer_gui draw procs take `scale` and an absolute rectangle, so this works directly. The original pixel layout relative to the 800x600 field is then lost.
- **Changes needed either way:**
  1. Make sure `viewer.gui` is loaded in Game mode. The `.Game` case of `viewer_set_mode` (viewer.odin:579) loads nothing. Smoke paths call `viewer_start_map` directly (viewer.odin:1570, 1594, 1608); I did not check whether the GUI is loaded there. Guard with `if !viewer.gui_loaded { viewer.gui = load_gui_view(...) }`.
  2. Add a layout-by-name drawer, or synthesize `Definition_Field`s for virtual controls.
  3. Fix the layout hotspot sign (section 3).
  4. Add an FNT text drawer (section 4).
  5. Add a generic list widget, reusing job_menu_layout's scroll and hit logic plus scrollbar sprites 39/40. Mind the row-offset bug.
  6. Feed `Gui_View.pointer`, `pointer_down` and `press_id` from game input. Better: keep separate game-window pointer state so the menu flow is untouched.
  7. Possibly a sprite-loading path that accepts a raw palette path or other archives, if the in-game art is not in data.lib or not tied to a gui.cif style.
  8. Keep using `view.unresolved` and the cached textures. All uploads already flush the batch (viewer_resources.odin:119), so cache misses inside a texture mode are safe.
- **Gap the stock data leaves:** gui.cif has no in-game screen and layout.cif only has three-part strips. A character window frame has to be composed from individual sprites (for example the 43-48 boards, sprite 22, sprite 54, or art in gui_packed.bmd / gui_packed_bobs.bmd) with `gui_graphic` + `draw_gui_graphic`, not from a GUI_LAYOUT.

## Verified vs guessed

- **Verified by reading code and data:**
  - FNT text and `view.fonts` are unused.
  - All 20 artwork layouts are top-row only, and which layouts and styles controls use.
  - The tiling and cropping behaviour.
  - The listbox row-offset bug.
  - Sprite sizes and hotspots (S/rahmen/list.txt).
  - The game-frame insertion point and the cover-blit crop.
- **Inferred, not checked against the original:** the layout hotspot sign should be "add"; the per-state palette mapping; the char-32 glyph slot rule.

## Files produced (all in the scratchpad)

- S/gui_report_full.txt (gui_report probe output; its layout summary prints with garbage leading bytes, a probe string-lifetime bug) (scratch analysis, not kept)
- S/layout_cif.txt (scratch analysis, not kept)
- S/gui_cif.txt (scratch analysis, not kept)
- S/rahmen/list.txt and S/rahmen/sprite-NNN.ppm (scratch analysis, not kept)
- S/rahmen_frames_sheet.png and S/rahmen_frames_sheet.txt (scratch analysis, not kept)
- S/rahmen_box_sheet.png (scratch analysis, not kept)
- S/pal/grey80.txt (scratch analysis, not kept)
- S/ppm_sheet.py (contact-sheet helper) (scratch analysis, not kept)

S is the scratchpad directory (scratch analysis, not kept), so the two images to view were:
- (scratch analysis, not kept) rahmen_box_sheet.png
- (scratch analysis, not kept) rahmen_frames_sheet.png
