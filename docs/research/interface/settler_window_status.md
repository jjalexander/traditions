## Settler window (mode 1) contents: what each element shows and when, Cultures.exe Build 227

**How I checked it.** I disassembled Cultures.exe with re/gui/d.py (scratch analysis, not kept) (`python -P`) and compared it against orig-71, orig-72 and orig-73 at full resolution. Panel origin is (1708,700), because the panel sits at screenW−212, screenH−380. I edited no repository files. Scratch crops are in (scratch analysis, not kept), and the command-list dump is (scratch analysis, not kept).

**Helper facts used throughout. All are verified in code; the flag bits are matched to the MasterType values in docs/JOB_SYSTEM.md.**
- **Job record:** [0x4bcf80] + job*0x1d4. Offset +0x18e is the MasterType byte: 2 human, 4 male, 8 female, 16 child, 32 baby, 64 master, 128 soldier.
- **Flag tests on that byte:**

| Function | True when |
|---|---|
| 0x41201b | human |
| 0x412059 | male |
| 0x412079 | female |
| 0x412099 | adult: not child and not baby |
| 0x4120bd | child |
| 0x4120de | baby |

- **Job number:** +0x16e of the job record holds it. 0x41264d = merchant (72). 0x412605 = scout (73), or 30, which no creature type uses. 0x435c06 = building constructor (55 or 11).
- **Person struct (0x412170):**

| Offset | Meaning |
|---|---|
| +4 | home house id (0x4121bb) |
| +6 | workplace id (0x4121ce) |
| +0xc | spouse id |
| +0x25..+0x28 | bonus points spent on Strength, Endurance, Rhetoric, Piety (0x416ec5) |
| +0x29 | available bonus points |
| +0x2e | 80-entry activity log of {type, count, …} |
| +0x170 | needs object (0x412f1f) |
| +0x174 | feedback state (0x412f2a) |

- **Predicates:**

| Function | True when |
|---|---|
| 0x41247b | has workplace |
| 0x41245b | has home |
| 0x4124b5 / 0x416732 | married (spouse ≠ 0xffff) |

### (a) Status icons: table 0x4a6518, 10 records of 24 bytes

**Record layout:** {u8 vis[4], i32 type, i32 mask, i32 litSprite, i32 darkSprite, i32 good}.

**Visibility (0x44d33c), one byte per class:**
- vis[0]: adult man who is a soldier.
- vis[1]: adult man who is not a soldier.
- vis[2]: adult woman.
- vis[3]: child or baby.

**Lit test (0x44d386):**
- type 0: (u16 [needs+0x138] & mask) ≠ 0, i.e. he owns that item.
- type 1: has workplace.
- type 2: has home.
- type 3: married.
- types 4, 5 and 6: the home house's byte +0x6a, +0x6b or +0x6c is non-zero.

| # | Sprites lit/dark | Meaning | Lit when | Shown for (vis) | Tooltip |
|---|---|---|---|---|---|
| 0 | 219/220 | beer (good 26) | owns item bit 8 | soldier | "beer" |
| 1 | 203/204 hammer | Workplace | workplace assigned | civilian man | lib0 319 "Workplace" |
| 2 | 205/206 | wooden tool (good 12) | owns bit 1 | civilian man | "wooden tool" |
| 3 | 207/208 | iron tool (good 13) | owns bit 2 | civilian man | "iron tool" |
| 4 | 209/210 | shoes (good 16, "Boots") | owns bit 4 | any man | "shoes" |
| 5 | 211/212 | Home | home assigned | everyone | lib0 318 "Home" |
| 6 | 213/214 rings | Partner | married | everyone except children | spouse's name, else lib0 317 "Partner" |
| 7 | 215/216 | crockery stock in home (good 18) | home+0x6a > 0 | everyone | "crockery" |
| 8 | 217/218 | furniture in home (good 17) | home+0x6b > 0 | everyone | "furniture" |
| 9 | 223/224 | "oil" (good 25, internally Incense) in home | home+0x6c > 0 | everyone | "oil" |

- **Tooltip text (0x44d544):** goods names come from lib3 NameText (singular form, 0x40354d(1)).
- **Wear or stock bar (0x44d47e):**
  - Types 4–6: pct = byte*100/40. Type 0: pct = 0x45bc14(mask)*100/200, probably item wear.
  - If pct ≠ 0 and the icon is lit, a small bar is drawn at (x−6, y+12, 12, 3): style-2 fill, then the colorbar gradient. The tooltip becomes "%s - %d%%".
  - Code only; no capture shows it.
- **Placement:** k counts *visible* icons, not the record index. Position is (108+16k, 71), wrapping after five to row y=87 (0x44d9dd). The sprite is drawn at that point plus its hotspot. The hover rect is (x−7, y−7, 14, 16).

**Verified against the captures:**
- Visible counts: druid and constructor show 9 icons (5+4), the archer 7 (5+2), Ragna 5. Each matches its vis column.
- Pixel position: druid sprite 203 has its top-left at panel (103,64) = (108−5, 71−7).
- Lit or dark, measured as peak channel value over each slot's bbox (lit sprites peak at 239–255, dark at ≤159):
  - Druid: only the Workplace icon is lit (255); the rest are 142–158. Consistent with his function bar having Jump-to-workplace and no home or spouse buttons.
  - Archer: all dark.
  - Constructor: all dark.
- **Correction to r5:** field +8 is not a need bitmask. It is the item mask tested against needs+0x138.

### (b) Info lines (mode 1, 0x44d9fa–0x44dcd9)

**Line writer:** a {surface, x, y} object initialised at (27,97) by 0x451e28. 0x451f7b(text) draws in style 1 and advances 12 px per line. It wraps at panel width − 20, and continuation lines restart at x=27.
- Verified: bullet tops at y=100 and 112, and the wrapped "mushroom." starts at x=27.

**Calls:** mode 1 calls 0x451f7b from exactly six sites: 0x44da77, 0x44dab5, 0x44db00, 0x44dba2, 0x44dbd1 and 0x44dc30. In order:

1. **Lines 1–3 are shown only for an adult man (0x412099 and 0x412059).**
   1. **"* worked %d times recently"** (lib0 122). Shown if the work count is non-zero. The count is 0x412bb4(1): it sums the count byte of log entries whose type is 1.
      - Seen in orig-72: "worked 2 times recently".
   2. **"* wants to be a %s"** (lib0 109). Shown if [cr+8] ≠ 0xffff and [cr+8] ≠ the current job [cr+6]. I read [cr+8] as a pending target job; 0x412bfe treats it as "target, otherwise current". Code only.
   3. **"* has nothing to do at the moment"** (lib0 110). Shown if he is not a scout, not a soldier, has no workplace and is not a merchant.
      - Seen in orig-73 (the constructor).
   4. **Soldier instead of line 3:** 0x44eced draws a 2x2 stat block and y advances 34. The cells are sprite 233 attack (tooltip 313), 234 defence (314), 236 attack radius (315) and 235 guard range (316). Icons sit at x and x+50; values at x+32 and x+82.
      - Seen in orig-71: 15, 20, 8, 12.
2. **"* wants to marry %s"** (lib0 119). Shown if 0x45cfac(player, 5, id) passes (meaning not traced) and 0x416cca returns a candidate. 0x416cca only returns one when he is unmarried: a proposed partner, or the best-scored of four candidates. Code only.
3. **"* ate %d times recently"** (lib0 123). Shown if 0x412bb4(2) ≠ 0. Code only. 0x412bb4(3) is also computed and then discarded.
4. **Feedback line** for any adult human. It is "* " + 0x455b8c(feedback state), which builds:
   - "&lt;name&gt; " + lib5 (ONGAME_CREAT_FEEDBACK) text [fs+4], with {GOOD}/{A_HOUSE} parameters filled by 0x472bd9;
   - then optionally " " + lib5 text [fs+0x10];
   - then ".".
   - The line is skipped if [fs+4] = −1.
   - Seen in orig-72: "Herjolf is busy and need mushroom." = lib5 1 "is busy" + lib5 15 "and need {GOOD}".
   - Ragna's "is looking for company" (lib5 36) is drawn by the mode-2 path; it calls the same builder at 0x44e713.
5. **Merchant only (code only):** after y += 3, up to 10 goods from his trade agreement (struct via [cr+0x4a], +8, 0xff terminates). Each is drawn as a goods icon at x=30+14i, line y+5 (0x451f99), with a goods-name tooltip.

**Ids with no immediate-id GetText site in mode 1:** 104–108, 111–114, 117, 118, 120, 121, 124. Mode 2 uses 105, 107, 119, 120 and 123. This rests on immediate ids plus the six-call-site list; computed-id sites exist elsewhere in gettext_ids.txt. Text 115/116 are fetched via a register and belong to the Diplomas list below.

### (c) Diplomas listbox (0x44dcd9 and 0x44de70–0x44df3c)

**Contents** (adult man, listbox exists):
1. The code fills a 13-byte mask with 0x41299b and loops job 0..99.
2. If no set bit belongs to a job whose MasterType has 0x40 (master), the list is just cleared. There is no header and text 117 "none" is unused.
   - Seen in orig-71 and orig-73: an empty box.
3. Otherwise:
   - Header row AddRow("Diplomas:" lib0 115, 0, 0, 1, 0).
   - One AddRow(sprintf(lib0 116 "  * %s", jobName(j)), 0, 1, 0, 0) per master job j, in job-number order.
   - The scroll position is saved and restored.
- Whether 0x41299b is exactly the certificate set or the permitted-job set is not traced. Only master types pass the filter either way.

**There is no per-trade glyph.** The mark before "Druid" is the crown, slot 0x3B ('['). It comes from the master name "[ Druid" (ONGAME_CREATURES); every master name starts with "[ ". The same crown appears before the trade under his name.
- Verified: the row pixels in orig-72 match the crown glyph in Font00_7.

**Rows are 12 px.** 'D' tops are at y=177 (header) and 189; the crown top is at 188. Text is at listbox (24,175) + (3, rowY+1), with the style −3 offset. This answers r5's open question.
- Leading "  " measures 6 px, which supports a 3-px space.

### (d) Needs rows (0x44de19–0x44e174)

**Table 0x4b37e8, 5 dwords per row: {label text, unused, icon A status#, icon B status#, field}.**

| Row | Label (lib0) | Icon A | Icon B | Field |
|---|---|---|---|---|
| Food | 382 | #4 shoes (209/210) | #7 crockery (215/216) | 0 |
| Sleep | 383 | #4 shoes | #8 furniture (217/218) | 1 |
| Entertainment | 384 | #6 partner (213/214) | — | 2 |
| Religion | 385 | #9 oil (223/224) | — | 3 |

- **Icons:** drawn at (105, y+7) and (123, y+7), y = 252/272/292/312. Visibility, lit/dark and tooltips use exactly the status-table predicates above. Hover rects are (98,y,14,16) and (116,y,14,16).
  - Verified: Food icons have top-left at (98,254) and (115,253). Druid, archer and constructor captures show shoes+crockery, shoes+furniture, rings and oil.
- **Label:** at (24, y−2). Style 1 if the need is active, style 3 (dark) if not.
  - The check reads 0x4087c5(job record +0x18a, i.e. JobLevel) and picks u16+0 (Food), u16+2 (Sleep), u8+5 (Entertainment) or u8+4 (Religion).
  - I *infer* this maps to jobdescription.cif Energy, Condition, Motivate[1] and Motivate[0]. The record layout is not traced.
  - All captures fit: druid master is level 3 with "Motivate 0 20", so Entertainment is bright and Religion dim. Archer (level 9) and constructor (level 0) have "0 0", so both are dim.
- **Bar:** (22, y+10, 48, 5): bevel, shrink by 1, style-2 fill, colorbar gradient. Tooltip "%s %d%%". Values:
  - Food: needs+0x126 *100/10000.
  - Sleep: needs+0x128 *100/10000.
  - Entertainment and Religion: 0x45a233(0 or 1) *100/250.
- **Pips:** n = person[0x25+field], i.e. points spent on Strength, Endurance, Rhetoric or Piety. Ten pips at x=134+3i, y+5: sprite 286 for i<n, 287 otherwise. They are 4x7, so they overlap by 1 px.
  - Verified: first pip at (134,257).
- **"+" buttons:** 11034–11037 at (168, y−2).
- **Bonus line:** if person+0x29 > 0, "Available: " (lib1 6) at (22,334), then that many 286 pips at x = textWidth+22, step 3, y=337. Otherwise "No points available" (lib1 7).

### (e) Function bar and command list (0x44c588)

**How the bar is built.** One list is built for every command; the ring uses its flag=1 entries and the bar its flag=0 entries. The bar takes flag=0 records with a zero rect, in list order, at (11+20i, h−30, 20, 20) with the small remap. Commands not found in 0x4b2f30 are skipped. The bar is rebuilt whenever a hash of the list changes (0x44b8f8–0x44b927).

**List order, with conditions (bar entries in bold):**
1. 11044, 11045, 11043, 11042: no record in either button table, so never drawn.
2. **11038 Jump to viking (125)**, 11039 minimise (explicit rect), **11040 Rename (143)**: always.
3. If job record +0x164 & 0x100: ring 11014–11017 (go to, sleep, eat, stop), plus 11018/11019 (build post, clear forest) for a scout. Otherwise, if not a child: 11013 go to.
4. If adult male human, not scout, not merchant: 11007 assign workplace. If he also has a workplace: 11008, then 11009/11010 unless constructor or soldier, then **11011 Jump to workplace (118)**.
5. If merchant: 11020; **11025 Show first trade post (289)** + 11023 if assigned, else 11021. Then **11026 (290)** + 11024, else 11022.
6. If male: 11034–11037.
7. If target or current job is constructor: 11012 build house.
8. If adult male, not soldier: 11006 change profession.
9. If adult human: 11003 assign home. If he also has a home: 11004 detach, **11005 Jump to home (119)**.
10. If married: **11029 Jump to spouse (120)**.
11. If adult, unmarried, not soldier: 11030 search spouse.
12. If 0x412adf (adult woman, married, has home, home flag 8 and 0x414784): 11032/11033 boy, girl.
13. Always: **50000 Observe viking (232)**.

**Resulting bar order:** 125, 143, [118], [289, 290 merchant], [119], [120], 232.
- Verified: druid shows 125, 143, 118, 232; archer, constructor and Ragna show 125, 143, 232.

**Handlers:**
- 11038 calls 0x44cdf3 once: it gets the settler's map position (0x44ce24) and centres the main view there (0x40f13a).
- 11029 selects the spouse (0x43321e).
- 11011 and 11005 select the workplace or home house via 0x433275. Whether the camera also moves is not traced.
- **Observe viking (50000):** handled in the window's 0xc350-based switch (0x44b135, table 0x44b7df, case 0 at 0x44b14b). It toggles byte [win+0xba]. Each window update tests it (0x44b8ac) and, while set, calls 0x44cdf3, so the camera keeps following the settler.
  - Nothing I found clears it except clicking again; window destruction on deselect presumably ends it. Whether the button shows a pressed state is not traced.

### Still guessed or untraced
- 0x45cfac gate on line 119.
- Exact meaning of the 0x41299b mask.
- What job +0x164 bit 0x100 means: probably "can take direct orders" (go to, sleep, eat, stop).
- Job-level record layout behind the dim needs labels (inferred from the captures).
- Whether 0x45bc14 is item wear.
- Lines 109, 119 and 123, the merchant goods icons, and the small status wear bars are code only; no capture shows them.
