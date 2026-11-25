## Cultures.exe Build 227: the right-click action ring

I worked from static disassembly and one capture (orig-73). Nothing was run, and I changed no tracked files. One untracked file, src/cultures/viewer_ingame_gui.odin, now shows in `git status`. It is not mine and probably comes from another agent.

"Verified" below means read directly in code or measured in a capture. "Guess" means my own inference.

Field names come from the data and docs:
- Creature-type field +0x18e is `MasterType`: 2 human, 4 male, 8 female, 16 child, 32 baby, 64 master, 128 soldier. This follows docs/JOB_SYSTEM.md and the bit tests below.
- Type field +0x16e is `MasterJob`.
- Type field +0x164 is the OR of `WalkOn` values. The key hash is "wkon" at 0x402a53, and the field is written at 0x402adb.

### 0. How the ring is built (verified)
- **0x44c030 builds the ring** for the settler window object `esi`.
  - Modes 1–4 (creatures) jump to 0x44c194.
  - 0x44c511 fills a list of command ids, and the code walks that list in order (0x44c25b).
  - Each id is looked up in the table at 0x4b2f30. Ids with no record (11042–11045) are skipped.
  - Only records with flag=1 (`[rec+0x14]`) become coins.
- **The list builders are:**
  - 0x44c588 for one creature (modes 1 and 2).
  - 0x44c833 for a group (modes 3 and 4).
  - 0x44c910 for houses (modes 5–12). Houses use the table at 0x4b36b0 and a different layout, which I did not analyse.
- **Ring order is the order of the list code, not table order or sprite order.**
- **Geometry** (0x44c1da–0x44c318):
  - The angle starts at 0 (fldz) with radius 50.0. Each step is 0.6981311 rad (40°).
  - Button top-left = (cx + trunc(sin a·r) − 16, cy − 16 − trunc(cos a·r)). It is 32x32, built by 0x48d0d0. sin is 0x4996e4 (fsin), cos is 0x499634, and 0x498a58 truncates.
  - So the first coin is at the top and the order runs **clockwise**.
  - After a step, if a ≥ 6.28318 (0x4a6514): a −= 2π, the step becomes 30° (0x3f060a8b) and r += 35 (0x4a6510).
  - So buttons 1–9 sit on r=50. Button 10 onwards sit on r=85 at 30° steps starting at the top. Because of float rounding the second ring wraps only after 13 buttons.
  - Coins are not clamped to the screen.
- **Each coin** is created by 0x4481b5(rect, cmd, sprite).
  - Its tooltip text comes from 0x44acba: `GetText(lib,text)`, plus `" (" + key name + ")"` when the record has a key action. Examples: "Go to (G)", "Change profession (B)".
  - 0x448212(kind) sets its remap.
  - The coins are kept in the list at `[esi+0x31ac]`.

### 1. Which commands are offered (0x44c588; verified unless marked)

The list always starts with 11044, 11045, 11043, 11042, 11038, 11039 and 11040. None of these is a coin: they are either not in the table or have flag 0. Then, in this order:

| Order | Command (sprite) | Condition |
|---|---|---|
| A | 11014 Go to (110), 11015 Sleep! (115), 11016 Eat! (108), 11017 Stop! (116) | `0x455147(0x412f2a(cr))`: the type found via human-record+0x174 has WalkOn bit 0x100 (0x45515f) |
| A, then | 11018 Build a post (111), 11019 Clear forest (164) | additionally 0x412605: MasterJob ∈ {73 scout, 30}; no job 30 exists |
| A, else | 11013 Go to (110, same text and key 'g') | not baby (0x4120de) and not child (0x4120bd) |
| B | 11007 Assign workplace (101) | 0x4131b4: human, adult (0x412099 = no 16/32 bit), male, not scout/30, not merchant (MasterJob 72, 0x41264d). **Soldiers are not excluded.** Offered even when he already has a workplace. |
| C | 11008 Detach workplace (105) | B and has a workplace: 0x41249b, human-record+6 ≠ 0xffff |
| C, then | 11009 Set centre of workplace (113), 11010 Show work range (114) | additionally not constructor (0x4125e4: MasterJob 55/11) and not soldier |
| C, then | 11011 Jump to workplace | flag 0, so it goes on the bottom bar |
| D | Merchant only (0x41264d) | 11020 Change trade agreement (155) if 0x435cde: one of his posts belongs to another player. Post 1 (merchant record via +0x4a, field +0x1e): if set, 11025 (flag 0) and 11023 Clear first (160); otherwise 11021 Assign first (158). Post 2 (+0x22): 11026/11024 (161) or 11022 (159). |
| E | 11034–11037 "+" buttons | flag 0; male only |
| F | 11012 Build a house (102) | 0x4125f8: his pending job (`[cr+8]` if ≠ 0xffff and ≠ `[cr+6]`), else his current job, is 55 or 11 (constructor) |
| G | 11006 Change profession (103) | male, adult, not soldier |
| H | 11003 Assign a home (100) | 0x41314f: human, not child, not baby. **Offered even if he already has a home.** Women qualify. |
| I | 11004 Detach a home (104) | H and has a home (0x41245b, human-record+4). 11005 Jump to home goes on the bar. |
| J | 11029 Jump to spouse | bar only; married (0x4124b5, human-record+0xc) |
| K | 11030 Search spouse (112) | adult, unmarried, not soldier |
| L | 11032 Get a boy (107), 11033 Get a girl (109) | 0x412adf: human, adult, female, no child already pending (+0xe), married, has a home, home has house flag 8, 0x414784(home) |
| last | 50000 Observe viking | bar |

- **Never offered in Build 227:** 11027 Aggressive, 11028 Defensive, 11031 Follow scout. Their dwords occur only inside the table at 0x4b3110, 0x4b3140 and 0x4b34d0, with no other reference anywhere in the image. Their handlers still exist (orders 0x14, 0x15, 0x16).
- **Guess:** the WalkOn-0x100 test is read through human-record+0x174, which I did not trace. I assume it points to the settler himself. In the data only soldiers and scout_trainee carry `WalkOn 256`, which fits Build a post being nested inside that branch.

**Resulting rings, read from the code:**

| Settler | Ring, clockwise from the top |
|---|---|
| Constructor | Go to, Assign workplace, [Detach workplace], Build a house, Change profession, Assign a home, [Detach a home], [Search spouse] |
| Ordinary man | Go to, Assign workplace, [Detach workplace, Set centre, Show range], Change profession, Assign a home, [Detach], [Search spouse] |
| Woman | Go to, Assign a home, [Detach], [Search spouse] or [Get a boy, Get a girl] |
| Soldier | Go to, Sleep!, Eat!, Stop!, Assign workplace, [Detach workplace], Assign a home, [Detach] |
| Scout | Go to, Sleep!, Eat!, Stop!, Build a post, Clear forest, Change profession, Assign a home, [Detach], [Search spouse]. With all optional entries this reaches 10, so the second ring is used. |
| Child or baby | No coins at all |

**Group selection** (0x44c833) checks every selected creature:
- If all of them pass WalkOn-0x100: Go to (11014), Sleep!, Eat!, Stop!.
- Then 11013 Go to, if every one is adult, passes 0x4128c3 (meaning unknown) and fails WalkOn-0x100.

**Checked against orig-73:** the expected constructor ring with no workplace, no home and unmarried is Go to, Assign workplace, Build a house, Change profession, Assign a home, Search spouse. That is exactly what the capture shows, clockwise from the top.

### 2. Ring fit in orig-73 (verified)
Script: (scratch analysis, not kept)

- **Measured gold-disc centres:** (1027.3, 811.8), (1059.5, 824.0), (1076.2, 854.0), (1070.2, 886.2), (1044.5, 907.8), (1010.3, 907.7).
- **Angles from the fitted centre:** 359.8°, 40.4°, 81.1°, 119.9°, 159.8°, 200.5°.
- **Circle fit through the disc centres:** r = 49.3, centre (1027.5, 861.6), rms 0.50 px.
- **The window's ring centre is (1029, 863).** The ring sprites are 30x30 with hotspot (−16,−16), so each disc's centre sits 1.5 px above and left of its 32x32 rect's centre. The disc fit therefore lands 1.5 px short of the window's ring centre.
- **Cross-check:** C=(1029,863) with the formula in section 0 gives sprite boxes that match the measured gold bounding boxes within 1–2 px. For example Go to: model x 1013..1042, y 797..826; measured 1011..1041, 797..826.
- **Visible remaps:** the Go to cross is red (kind 1), the hammer, house and circle icons are brown on gold (kind 2, yellow), and home and spouse are green (kind 3).
- **Hover cannot be checked here.** The cursor tip is at about (1037, 886), outside every button. The rim pixels of home and spouse match each other no better than same-family yellow coins do. So hover is code-only (see section 4).

### 3. Where the ring is centred (verified)
- **Right-click on your own settler:** the chain is 0x432b89 → 0x4407f0(open=right, 0, 1) → 0x44cf98(1, 0, 0). That sets `[b8]`=open and `[b9]`=1, and 0x44ba94(0) zeroes `[bc]`/`[c0]`.
  - 0x44c1f3 then stores the centre as `[c4]` = mouse.x + `[bc]` and `[c8]` = mouse.y + `[c0]`. The mouse is `[0x4cf000]+0x10/+0x14`, as words.
  - **So the ring is centred on the mouse position at the click, not on the settler's sprite.**
  - In orig-73, (1029, 863) lies on the constructor's torso because that is where the user clicked.
  - A rebuild while the ring is open (0x44b920 → 0x44c030(1), when the command-list hash `[esi+0xcc]` changes) keeps the old centre.
- **Space (action 29: char 32 or VK 0x06; 0x44b6aa and 0x44b852):** calls 0x44cf98(1, 1, 0).
  - 0x44cdf3 → 0x44ce24 → 0x412529 takes the creature's interpolated ground point on screen and moves it 16 px up (y−16, 0x44cf30). 0x40f13a then scrolls the view so that point is at the centre.
  - The ring is drawn at the screen centre (W/2, H/2, from `[0x4cf028]+8/+0xc`), so it surrounds the settler. If that path fails, it falls back to the mouse.
- **0x44ba94(arg≠0):** when the creature is closer than 80 px to the view edge, it scrolls the view and stores the shift in `[bc]`/`[c0]`, so a mouse-centred ring follows the scroll. The right-click path passes 0.

### 4. Remaps, hover, tooltip
- **Remap by kind** (0x448212; verified by r5 and the capture): 1 red, 2 yellow, 3 green.
- **Draw order** (0x4482bd): the masked-library shadow first, then the icon. The `_mouseover` remap is used while hovered (bit 15 of `[btn+0x18]`) and `_clicked` while pressed (state 2). This is code-only; no capture shows it.
- **Tooltip** (0x441740, drawn with the cursor):
  - It appears after a 500 ms delay (`+0x1f4`).
  - It is drawn by 0x447d37 with style `[0x4b1e5c]`, default 6. A chat command at 0x43e1a6 toggles it between 6 and 8.
  - The box is centred on the mouse x (left = x − 3 − textW/2, width textW + 6) with its top at mouse y + 25, clamped to the screen.
- **Cursor:** sprite 10 normally, 11 while the left button is held, 12 while the right button is held. With the hardware mouse these are mousenormal, mousepressed and mouseright.cur.
  - **There is no special cursor for target picking.** The fourth cursor, MouseMH, is used only by front-end code (0x46d377 → 0x4668e8).

### 5. What clicking each command does (verified)
- **Before any command:** a coin click arrives at the window's handler (0x44b5df) and goes to dispatcher 0x44a016(cmd).
  - First, for commands 11003–11040, 0x440d96 and 0x44094b close an open build-house window (`[mgr+0x54]`) and Change Trade list (`[mgr+0x58]`).
  - On success the OK sound plays (0x435380); on failure the error sound (0x435391).
  - **Then 0x44cf98(0,0,0) always closes the ring.**
- **Target-picking mode:** 0x432524(mode, sub, creature, arg, flagptr) stores the mode at 0x4bd078. It clears overlay bits in the cell array `[0x4bd040]` (0x41d6ca(3)) and makes the map view modal (0x441683).
  - **A hint is drawn under the pointer:** 0x4346c5 picks the text, and 0x4418b0 draws it in the tooltip style one line below the tooltip slot. Texts are lib0.
  - Mode 3 sub 1 shows 397 "Choose a home", sub 2 shows 398 "Choose a workplace", sub 3 shows 399 "Choose a stock".
  - Mode 13 sub 4/5 shows 411 "Send to", sub 6 shows 412 "Choose a place to search for food", sub 7 shows 404 "Choose a position for the guide", sub 8 shows 413 "Choose a place to clear the forest".
  - Mode 14 shows 415 "Show work range"; mode 15 shows 416 "Set center of workplace".
- **Commands that start picking:**

| Command | Picking mode |
|---|---|
| Go to 11013 | (13, 4, cr, 0) |
| Go to 11014 | (13, 5, cr, 1) |
| Eat! | (13, 6, cr, 1) |
| Build a post | (13, 7) |
| Clear forest | (13, 8) |
| Assign a home | (3, 1) |
| Assign workplace | (3, 2) |
| Assign first / second trade post | (3, 3, cr, 0/1) |
| Show work range | (14) |
| Set centre | (15) |

- **Picking a target:** a left click goes to 0x4324b5, which validates with 0x43267a.
  - **If the target is invalid:** the error sound plays and **picking stays active** (0x432519).
  - **Mode 13 (Go to and the others):** the clicked cell must have overlay bits 2 and 1 (0x41cafc). The meaning "explored and passable" is my guess.
  - **Mode 13 orders** (0x432e29 onwards; issued through 0x42cb9e):

| Sub | Order |
|---|---|
| 4 (civil Go to) | 0xa(cr, x, y) |
| 5 (Go to with arg 0) | 0xd(cr, x, y) |
| 5 (Go to with arg 1) | group move 0x434afb |
| 6 (Eat!) | 0x12 at the hovered object's position, for each WalkOn-0x100 member |
| 7 (Build a post) | 0xb |
| 8 (Clear forest) | 0xc |
| Mode 15 (Set centre) | 0x42c8dd(cr, pt) |

  - **Mode 3 (houses):** the hovered object must be a house (hover kind 2), owned by the local player (`[0x4bcf22]`), with its position passing 0x4367c6.
  - Home: needs 0x419c27(house, cr), then 0x42c867 assigns the home.
  - Workplace: needs 0x419c75(house, cr), then 0x42c8a2 assigns the workplace. Soldiers, and non-carriers sent to a type-flag-0x40 house, get order 0x1e instead (0x432ca3–0x432cfd). My guess is that the 0x40 house is a barracks.
  - Trade post: 0x41c29e, not already a post (0x435d3d), house flag 8 and 0x419dff, then order 0x17.
  - **When picking ends:** after every executed pick, 0x43261d ends picking. It also ends if the settler window is destroyed while picking (0x44ae86).
- **Workplace check 0x419c75**, in order:
  1. Built house (byte 8) with type flag 0x20: accepted while the worker count (0x41888c(0x20)) is below type+0x60.
  2. Soldier and type flag 0x40: accepted.
  3. Type 0x40 and he is not a carrier now or pending (jobs 17/60): accepted.
  4. Pending carrier and the house lacks type flags 8 and 0x40: rejected if 0x419e60 finds no slot or type bit 0 is set; otherwise accepted if 0x41888c(0x40) == 0 (one carrier place).
  5. Constructor (55/11): accepted if 0x41a648(house), or the house is under construction (byte 4) and the 0x4aa628 cost entry ≠ 0.
  6. Otherwise: the house type allows his job (0x40412d) and 0x418907(house, cr) == 0. My guess is that 0x418907 means "no free place".
- **Commands that act immediately:**

| Command | Effect |
|---|---|
| Detach workplace | 0x42c8c2 |
| Detach a home | 0x42c887 |
| Sleep!, Stop! | orders 0x13 / 0x11 to every selected settler |
| Search spouse | order 0x1d, after rechecking adult and unmarried |
| Get a boy / girl | order 0x1f(cr, isBoy) |
| Clear trade post | order 0x18 |
| Build a house | opens or brings forward the house-building window (0x440d33 → 0x4447df) |
| Change profession | 0x4408c6 → 0x4418ee, the job list at (mouse x − 10, y + 20), clamped |
| Change trade agreement | window 0x4438c0 |

- **After a job change:** when the job-change order runs (0x42d2ae → 0x44d068), a selected male human whose new job is not constructor, civilian, scout, merchant or soldier automatically enters Assign-workplace picking (0x44a016(11007)).

### 6. Closing the ring, and right-click on ground (verified)
**Mouse buttons:** event 0x20 is right button down and 0x40 is right button up. The evidence:
- Mouse field +0x1c sets raw bit 0x40 on press and 0x80 on release (0x48f554). The dispatcher at 0x4925ba maps those to 0x20 and 0x40.
- 0x48f740 tests +0x1c to choose cursor 12, the mouseright cursor.

**Ways the ring closes:**
- Any command click (0x44b60c).
- Esc (action 1, VK 0x1b), but only when the ring is open (0x44b69e); otherwise Esc falls through.
- A left click in the world: it reselects through 0x4407f0(0,…), or deselects on empty ground.
- Deselection, which destroys the window and its coins.
- A ground walk order (0x44cff6 ends with 0x44cf98(0,0,0)).
- A right-click on another of your own settlers selects him and reopens the ring at the new mouse position. An already selected settler keeps the selection (0x4329ec).

**Right button down (event 0x20) while picking:** cancels picking with the error sound (0x40f8b9).

**Right button up (event 0x40) on ground**, with no picking active (0x40f8f2):
- **When it walks:** creatures are selected (`[0x4bd09c]`==1) and the pointer is on empty ground or on a landscape object (hover kind 1).
- 0x44cff6 then issues Go to directly, with no ring:
  - If 11014 is offered: 0x434afb, a group or formation move.
  - Otherwise, if 11013 is offered: 0x434c5c, which sends order 0xa to each civilian and 0xd to each WalkOn-0x100 member.
- **If neither is offered** (children): 0x4324b5(right=1) runs. On empty ground it ends in deselection (0x4330a8), via the 0x42f958 check.

**Right button up on a settler:**
- Your own settler: select him and open the ring at the mouse.
- A foreign settler: 0x434eb2, with no ring. My guess is that this is an attack order.
- A house: 0x43300b.

**Code-read, not observed:** right button down cancels picking, and right button up then walks there. So a right-click on ground during Go-to picking would both cancel and walk.

### Files (scratch analysis, not kept)
- Fit script and 6x crop: (scratch analysis, not kept)
- Dumps (scratch analysis, not kept):
  - c511.txt: list builders
  - preds.txt: predicates
  - r1.txt: ring builder
  - dispatch.txt: command handlers
  - b0fa.txt: window messages
  - 261d.txt: picking mode
  - f709.txt: map mouse handling
  - cf40.txt: ring open and close, and Go to
  - 9d48.txt: workplace check
  - 24b5.txt, b89d.txt: minor
