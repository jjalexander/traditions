# Cultures (2000), Build 227: player orders and the combat UI

Scope: how the player commands soldiers, what the soldier windows show, how life is shown, cursors, combat sounds, "under attack" feedback and the alarm bell, plus what the manual says about the army. Static reverse engineering only: Cultures.exe was not run.

## Evidence tiers
- **[R]** Re-read in this pass with capstone (`pe.dis` (scratch analysis, not kept), exact instruction heads) or `full.asm` (scratch analysis, not kept), or read directly in the CIF/text dumps.
- **[I]** Inherited from earlier notes in the scratchpad (scratch analysis, not kept). Those notes were themselves code-read. I did not re-verify every address in this pass.
- **[G]** Inferred or guessed. Not settled by code.

Short names used below: `ring.md` = [../interface/settler_window_ring.md](../interface/settler_window_ring.md), `status.md` = [../interface/settler_window_status.md](../interface/settler_window_status.md), `mode2.md` = [../interface/settler_window_mode2.md](../interface/settler_window_mode2.md), `spec_heart.md` = [../rendering/spec_heart.md](../rendering/spec_heart.md).

## Conventions
- **Manual pages:** `[M p.N]` is the "===== PAGE N =====" marker in the manual text dump (scratch analysis, not kept). It equals the printed footer page. It does **not** equal the TOC numbering. GAME_RULES.md cites the soldier table as [M p.70-71], but in this dump the table is on p.54, so that citation needs checking.
- **Clocks:**
  - `timeGetTime` milliseconds, read through `[0x4a5338]` (0x492fb0), are wall-clock ms.
  - **Simulation step [R]:** 0x41b7b4 is a fixed-step accumulator on the game object `[0x4bcb58]`.
    - When at least **83 ms (0x53)** of timeGetTime has passed, it adds 83 to the last time and increments the step counter `[obj+4]`.
    - The loop 0x41b13b (called at 0x4524a5) then runs `[obj+0xc] + [obj+0x180]` steps. So `[obj+0xc]` is the steps per 83 ms, the game speed [G name].
    - `[obj+8]` counts ticks. Every 720 ticks (0x2d0, which is 60 s at speed 1) it calls 0x42bd36(tick/12).
    - That one "creature update" (for example a flinch decrement) is one such step is [G]: plausible, but not traced.
  - **Animation frames** advance at the CIF `Speed` (12 for the attack animations). Its unit is not settled.
- **RNGs:** both are Park–Miller generators (multiplier 16807, modulus 2^31−1) with the core at 0x48d600 and 0x48d680.
  - **Game RNG:** 0x41be55 calls into `[0x4bcb58]+0x14`, which jumps to 0x48d600 (raw). It is used for simulation results.
  - **UI/sound RNG:** the object at 0x4bdfa8, seeded 0x5432ace0 at 0x46422c.
    - 0x46423c returns the raw value.
    - 0x464246(n) returns 0..n inclusive, via 0x48d680, which is `value % (n+1)`.
- **Players:** the local player id is `[0x4bcf22]`. Animals belong to player 255.
- **Type records:** `[0x4bcf80] + type*0x1d4`.
  - The MasterType byte is at +0x18e, and bit 7 (0x80) means soldier.
  - MasterJob is at +0x16e.

---

## 1. Selection [R unless marked]

### 1.1 Selection manager and slots
The selection/picking manager is at 0x4bd078.
- +0 is the picking mode.
- +0x24 is the selection kind.
- +0x28 (0x4bd0a0) is a soldier count, written only when it is above 1.
- +0x2c (0x4bd0a4) holds **50 slots of 16 bytes**: {kind: 1 creature, 2 house, 3 landscape, 4 marker; uid at +4; id at +8}.
- Every "for each selected" loop in this report walks these 50 slots: 0x320 bytes, stepping 0x10 (for example 0x435029 to 0x435074).

### 1.2 Mouse dispatch
0x40f709 receives these mouse events:

| Event | Meaning |
|---|---|
| 1 | left button down |
| 2 | left button up |
| 8 / 0x10 | middle button |
| 0x20 | right button down |
| 0x40 | right button up |
| 0x80 | move |

The click executor is 0x4324b5, which calls 0x4328b9(Ctrl, Shift, isRight, hover).

**Modifier bits** are at `[0x4cf004]+0x18`, set at 0x48f224–0x48f24d from `GetKeyState`:
- bit0 = VK_SHIFT (0x10)
- bit1 = VK_CONTROL (0x11)

### 1.3 Clicking on a creature in normal mode (0x43299d)
1. It first plays **click_click** (0x43536f, SFX "Click_Click", volume 50 in ve_soundfx/soundfx.cif line 130).
2. **Foreign creature** (byte +3 differs from `[0x4bcf22]`):
   - A right click goes to **attack creature** (0x434eb2), described in 2.1.
   - A left click is ignored, so **enemies can never be selected**.
3. **Own creature, right click:** selects him, or keeps the selection if he is already selected (0x4329ec), and opens the command ring at the mouse [I ring.md §3].
4. **Own creature, left click:**
   - A plain click replaces the selection.
   - **Shift**+click adds (0x4333c1).
   - **Ctrl**+click toggles (0x433473). Ctrl takes precedence, so Ctrl+Shift toggles.
   - With either modifier, a selection that is not creatures (kind not 0 or 1) is cleared first.
   - **Double click:** a left click on an already selected soldier within **500 ms** of his selection timestamp `[cr+0x5c]` (stored at 0x412001, timeGetTime ms) goes to 0x434d59. The 500 ms window is counted from when he was selected, not from the previous click.
     - Without Shift the selection is cleared first (0x432a22–0x432a40).
   - **Modifier chain, re-verified:**
     1. 0x40f7ff–0x40f81c stores Ctrl (bit1) in `[ebp+8]` and Shift (bit0) in `[ebp+0x14]`.
     2. 0x40f84e–0x40f85d passes them as the 4th and 5th arguments of 0x4324b5.
     3. 0x4324ff–0x432512 forwards them as the 1st and 2nd arguments of 0x4328b9.
     4. 0x432a4a–0x432a8a: argument 1 (Ctrl) leads to toggle and argument 2 (Shift) to add.

### 1.4 Double click: select every soldier of the same class nearby (0x434d59)
- It walks all creatures and keeps the local player's live creatures whose class matches the clicked soldier's and whose **hex distance (0x423e23) to the clicked soldier is ≤ 20 (0x14)**. Each one is added through 0x43321e(id, 1).
- **Classes are tested by MasterJob:**

  | Class | Test | MasterJob values |
  |---|---|---|
  | archer | 0x402fb1 | 40, 44, 79, 80, 81 |
  | swordsman | 0x402fdf | 82, 83, 84 |
  | spearman | 0x403003 | 85, 86, 87 |

- **Rank is not compared.** All three ranks of a class are taken.
- The routine always ends with `call 0x435391` (**click_fail**) at 0x434ea7, unconditionally. That is a code fact; that it is audible as an error click is [G] until heard.

### 1.5 Box selection (0x434872)
- The drag must be at least 3 px.
- The existing selection is cleared unless Shift is held and the current selection is creatures.
- Every own creature whose sprite rectangle intersects the box is added, up to the 50-slot limit.
- Afterwards 0x433577 **removes civilians if at least one soldier is selected**.
- **Window mode** (0x44ccf6):

  | Soldiers selected | Window mode |
  |---|---|
  | more than 5 | 4 (grid) |
  | 2 to 5 | 3 (rows) |
  | 1 | single settler window, mode 1 or 2 |

### 1.6 Groups (`[0x4bd058]`: 6 groups of 0x194 bytes, 50 members {id, uid} each)
**Default key table** (0x4b3908): 16-byte records {action u32, vk u32, char u32, shift u8, ctrl u8}.
- The loader is 0x4525c2, which calls 0x4526b4(action, vk, char, shift, ctrl). It stores shift at entry+0xc and ctrl at entry+0xd.
- The matcher is 0x452600. It tests entry+0xc against bit0 (Shift) and entry+0xd against bit1 (Ctrl).
- A binding with no modifier does not require the modifiers to be up.

| Keys | Actions | Handler | Effect |
|---|---|---|---|
| Ctrl+1 … Ctrl+6 | 42–47 | 0x42e687 | **form** group: clear it, then add the selection |
| Shift+1 … Shift+6 | 48–53 | 0x42e6a5 | **add** to group: only soldiers, removing them from other groups |
| 1 … 6 | 36–41 | 0x42e7ba | **select** group: deselect all, add live members, post overview marker kind 0 for each |

- The test order at 0x44120d is 42..47, then 48..53, then 36..41. So Ctrl+Shift+n forms the group.
- **There are only six groups and only keys 1–6.**
- Other bindings from the same table:

  | Key | Action | Command |
  |---|---|---|
  | Space, or VK 0x06 (XButton2 [G name]) | 29 | open the ring |
  | 'm' | 30 | |
  | 'b' | 31 | |
  | 'a' | 32 | |
  | 'w' | 33 | |
  | 'g' | 34 | Go to |
  | 'y' | 35 | Stop |
  | 'o' | 23 | |
  | Tab, or VK 0x05 (XButton1 [G name]) | 22 | |

  Other key meanings are given in [I r4/r5].

---

## 2. Attack orders [R]

### 2.1 Right click on an enemy creature (0x434eb2)
1. It returns at once if the target is a **child** (0x4120bd tests MasterType bit 16 only). **Babies (bit 32) are not excluded.**
2. It then requires **0x41c270(local, targetPlayer)** to return 1, meaning the local player's attitude toward the target's player is hostile (≤ 30, see 6.1).
   - Player 255 (animals) fails this test, so **animals cannot be attacked by click**.
   - If the test fails, **nothing happens**: no sound beyond the click_click already played and no message.
3. For each of the 50 slots of kind 1 whose type has MasterType bit 7 (soldier), it issues **order 0xe (14)** through 0x42cb9e(player, 0xe, soldierId, targetId, −1).
   - Civilians in a mixed selection get nothing.
4. If n > 0 soldiers were ordered, it plays speech **0x4353ce(0, n/2 + 1)**: n/2+1 clips, each `data_v\ve_soundfx\speechfeedback\m1ok%02d.mp3` with the number = UI-RNG raw % 10 + 1.
   - The speech table at 0x4a5730 holds {count, fmt}: kind 0 = m1ok ×10, kind 1 = m1no ×18, kind 2 = m2ok ×2, and so on.

### 2.2 Right click on a house (0x43300b, re-disassembled with pe.dis)
- **Own house:** if any own creature is selected (0x43507f), every selected creature gets **order 0x1e** (go into the building) through 0x4350c1.
- **Foreign house:** if at least one own soldier is selected (0x435029), it calls **attack house 0x434f77**:
  - It requires 0x41c270(local, houseOwner).
  - Each selected soldier gets **order 0xf (15)** with the house id.
  - Then it plays the same speech, n/2+1 clips.
- **Left click on a house:**
  - An own house is selected (0x4330a8, then 0x4334a3).
  - A foreign house is selectable only if house byte +0 has mask 0x08 set and 0x419dff (type byte +0x48, mask 0x08) is true.
  - Otherwise nothing happens.

### 2.3 Right click on a foreign landscape object (0x435109)
- The object must be in the list `[0x4bd068]` (0x88-byte records, save chunk 'guar', owner at +8), and the owner must be hostile (0x41c270).
- Each selected soldier gets **order 0x10** at the object's x/y (+0x0a, +0x0c), with a per-creature voice (0x435486).
- What the object is remains [G]. It may be an enemy signpost or guard post; see the open questions.

### 2.4 Order dispatch (0x42ceb2, jump table 0x42d8b6; creature handlers reached through 0x412f2a = person+0x174)

| Order | Handler | Effect |
|---|---|---|
| 0xd | 0x455175 | move (Go to) |
| **0xe** | 0x455208 | attack creature: task **0x2b (43)**, only if the type passes WalkOn 0x100 (0x455147) and the creature is not in state 0x18 |
| **0xf** | 0x4552ae | attack building: task **0x2c (44)** |
| 0x10 | 0x4552f9 | needs WalkOn 0x100 and not state 0x18; calls 0x412909 and 0x455559, then task **0x2d (45)** at (x, y) |
| 0x11 | 0x455428 | Stop |
| 0x12 | 0x455491 | Eat (at a picked position) |
| 0x13 | 0x4554de | Sleep |
| 0x14 | 0x42d562 | person+0x24 = 1 |
| 0x15 | 0x42d572 | person+0x24 = 2 |
| 0x16 | 0x45bb21 | follow scout |
| 0x1e | 0x415c1f | go into building |

**Stance byte person+0x24.** "Person" is the record returned by 0x412170, from the pool `[0x4bcb4c]`, indexed by `[cr+0x48]`.
- It is **initialised to 1** at 0x416500 at the end of the person constructor 0x416409 (allocator 0x416367, called from 0x41156d).
- It is read only at 0x45920e: when it is 1, the idle soldier runs a search at his **guard range** (0x412119, type +0x1c5) through 0x4555ab.
- So **the default stance is the "aggressive" (search-at-guard-range) one**.
- **How far the writer/reader enumeration goes:**
  - Scanning every `call 0x412170` followed within 3 lines by a `+0x24` access finds only 0x42d569 and 0x42d579 (writes) and 0x45920e (read). 0x414ed6 is a `lea` into the graveyard copy.
  - The other `[reg+0x24]` byte writers are different structures:
    - 0x41455f–0x41461d write 1..7 to the **creature** record. Their callers pass the creature itself, for example 0x45a6f8, where the same register is also the argument of 0x412170.
    - 0x4031f4 is a 0x4c-byte CIF parser record.
    - 0x45c404 is a two-slot cycler.
  - Accesses through other pointer paths cannot be excluded by this scan.
- The commands that would change it, 11027 "Aggressive mode" (lib0 289) and 11028 "Defensive mode" (290), have dispatch code (0x44a56b and 0x44a5b6) but are **never put in any ring and have no key** [I ring.md]. So in Build 227 every soldier stays at stance 1 forever.

### 2.5 Into a building (0x415c1f)
- Archers only enter houses with type flag 0x80 (defensible), checked through 0x419c75.
- Civilians are given a home or a workplace, or take shelter (0x455854) when the house is in defence mode (house flag 0x20).

---

## 3. The command ring for soldiers [I ring.md, R where marked]

### 3.1 Geometry
- Radius 50 px, 40° steps, clockwise from the top.
- Buttons from the 10th on use radius 85 px and 30° steps.
- **Centre:**
  - Right click: the mouse position at the click.
  - Space (0x44cf98(1, 1, 0)): the selected creature's ground point minus 16 px, with the view scrolled so it is at screen centre.

### 3.2 Entries
**Single creature list** (0x44c588) for a soldier, all passing WalkOn 0x100.

The columns below were re-read [R] from the button table at 0x4b2f30: 0x30-byte records with the command at +0, the lib0 text at +8, the sprite at +0xc, the colour kind at +0x10 (1 red, 2 yellow, 3 green) and the key action at +0x2c.

| Command | lib0 text | Sprite | Colour | Key (action) | Note |
|---|---|---|---|---|---|
| 11014 Go to | 291 | 110 | 1 red | 'g' (34) | |
| 11015 Sleep! | 292 | 115 | 1 red | none | |
| 11016 Eat! | 293 | 108 | 1 red | none | |
| 11017 Stop! | 294 | 116 | 1 red | 'y' (35) | |
| 11007 Assign workplace | 283 | 101 | 2 yellow | 'a' (32) | soldiers are not excluded |
| 11008 Detach workplace | 284 | 105 | 2 yellow | none | only if he has a workplace |
| 11003 Assign a home | 302 | 100 | 3 green | 'w' (33) | |
| 11004 Detach a home | 303 | 104 | 3 green | none | only if he has a home |
| 11013 Go to (civilian or mixed) | 291 | 110 | 1 red | 'g' (34) | |
| 11027 Aggressive / 11028 Defensive | 289 / 290 | 132 / 133 | 1 red | none | never listed |
| 11046 Toggle defence mode (house) | 322 | 153 | 5 | none | |

**Group list** (0x44c833): if every member passes WalkOn 0x100, it offers 11014, 11015, 11016 and 11017; otherwise 11013 Go to when appropriate.

**There is no Attack, Guard, Patrol or Stand entry.** Attack is right click only. "Stand" is Stop!. Guard and patrol do not exist as orders.

### 3.3 Button actions
- Go to (11014) enters picking mode 13 sub 5. The hint under the pointer is lib0 411 "Send to".
- Eat! enters picking (13, 6) with hint 412 "Choose a place to search for food".
- Sleep! and Stop! issue orders 0x13 and 0x11 to every selected creature at once.
- A valid pick plays click_confirm (0x435380). An invalid pick plays click_fail (0x435391) and stays in picking.
- A right button press during picking cancels it with click_fail (0x40f8b9).

### 3.4 Right click on ground (0x40f8f2) and on the overview map (0x41016d)
- Both go through 0x44cff6, then play click_confirm and close the ring.
- If 11014 is offered, this is the **group move 0x434afb** [R]:
  - It rejects a target whose area id (0x41c839) is 0xff.
  - A member whose own area (0x4126c1) differs is skipped, and click_fail plays at the end.
  - The **first** ordered member goes exactly to the target.
  - **Scatter for every later member:**
    1. Start at the target.
    2. Up to `maxSteps = 2 + (k ≥ 5)` times, where k is the number of members already ordered: pick `dir = UI_RNG_raw % 6` (0x46423c). If 0x436a01(point, dir) allows it, step one hex in dir (0x423eda). Stop early once the hex distance to the target is ≥ 3.
    3. Issue order 0xd to that point.
  - It posts overview marker kind 0 at the target and plays speech 0x4353ce(0, n/2+1).
  - The scatter uses the **UI** RNG, not the game RNG. The order carries explicit x/y, so the simulation stays deterministic.
- If 11014 is not offered but 11013 is, 0x434c5c sends order 0xa to civilians and 0xd to WalkOn-0x100 members [I].

### 3.5 Cursors and hover
- **Cursor sprites:** 10 normal, 11 while the left button is held, 12 while the right button is held (mousenormal, mousepressed, mouseright.cur).
- **There is no attack cursor and no cursor change over enemies**; MouseMH is front-end only [I ring.md §4].
- No hover highlight of enemy units was found. Enemies cannot be selected, so their heart is never drawn [R, 1.3].

---

## 4. Soldier windows [R, layout coordinates I status.md / mode2.md]

### 4.1 Stat getters (type record)

| Stat | Getter | Field | CIF source | Note |
|---|---|---|---|---|
| attack | 0x412133 | +0x1c2 | AttackDefense, word 1 (parser 0x40289f) | a value of 0 reads as **10** |
| defence | 0x412156 | +0x1c3 | AttackDefense, word 2 (0x4028aa) | |
| attack radius | 0x4120ff | +0x1c4 | AttackRange, word 1 (0x402878) | |
| guard range | 0x412119 | +0x1c5 | AttackRange, word 2 (0x402883) | |

**Values from creatures.txt:**

| Kind | Attack / defence, rank I, II, III | AttackRange |
|---|---|---|
| swordsman | 50/50, 60/55, 70/60 | 1 12 |
| spearman | 20/30, 25/30, 30/30 | 2 12 |
| archer | 15/20, 25/20, 35/20 | 8/12/18 by rank, then 12 |

- The guard range is 12 for every soldier.
- **Manual table p.54** gives the same pairs, for example Archer I 15/20/8/12 and Swordsman III 70/60/1/12.

### 4.2 Stat block (0x44eced)
- **Row 1:**
  - sprite 233 (attack) at (x+13, y+8), with its value `%d` at x+0x20;
  - sprite 234 (defence) at (x+0x3f, y+8), with its value at x+0x52.
- **Row 2** at y+15: sprite 236 (attack radius) and sprite 235 (guard range).
- **Tooltips:** 50×14 rectangles with lib0 313 "Attack strength", 314 "Defence ability", 315 "Attack radius", 316 "Guard range".
- **In the single settler window** (0x44db25) the block replaces info line 110, and y advances 0x22 afterwards.
- **Barracks list** (0x45026a), per soldier:
  - mini view and name;
  - a **50×8 life bar** filled to life·100/200 %, tooltip `%d%%`;
  - trade name, then the stat block.
  - Rank names are lib0 339–347; 348 is "Support with beer" and 349 "Leave barracks".

### 4.3 Life display
- **Life value:** the byte `[0x412f1f(cr)+0x12a]` (person+0x170+0x12a), range **0..200**.
  - It is set to 200 (0xc8) at 0x45a0f3 in the person-state constructor 0x45a058.
  - 0x45a2ad(delta) clamps to 0..200 and returns true when the result is 0.
- **Heart sprite:** `256 + (100 − life*100/200) / 10` (integer division), giving sprites 256 (full) to 266 (empty) in vg_gui_icons.
  - It is remapped with the owner's colour table `sign_player%02d` (0x42a3a5) [I mode2.md].
- **Where the heart appears:**
  - in the world, 46 px above every **selected** creature [I spec_heart.md];
  - in the single settler window at (101, 35) with tooltip `%d%%`;
  - in mode-3 rows and mode-4 grid cells.
- **Mode 3 rows** (2–5 soldiers): row i at (20, 35+40i), 130×38.
  - mini view at (+0x15, +0x24); name at (+0x35, +9);
  - food sprite 20 with a 46×7 bar at (+0x42, +0x16);
  - sleep sprite 21 with a bar at (+0x42, +0x1f);
  - heart at (+0x7b, +0x1f).
- **Mode 4 grid** (more than 5 soldiers): window 170×258 on boards 165/166.
  - col = i & 3, row = i >> 2.
  - x = col·30 + (row odd ? 45 : 30); y = row·rowH + 60, where rowH = min(60, 180 / ((n+3)/4)).
  - heart at (x+2, y−40).
- **Enemy life is never shown.**

---

## 5. What a hit does on screen and in sound (0x45bd1c(damage, attackerPlayer)) [R]
0x45bd1c is called on the victim's person+0x170 object. Its callers are melee 0x45b323 and the arrow impact 0x431b71. The damage amount itself is another dimension's subject. Steps in order:

1. **0x41c1f9(victimPlayer, attackerPlayer, −100):** the victim player's attitude toward the attacker gets −100, clamped to 0, so it becomes **hostile**. This happens even when damage is 0.
2. If damage == 0, the rest is skipped (jump to 0x45bee3).
3. **If the victim's cell is visible** (0x4367c6):
   - overview **marker kind 2** (red) at the cell (0x4406e8);
   - **blood particle** type 3 (0x431f55(x, y, 0, −4, victimPlayer)). It lasts 2000 (units [G], probably ms) and uses particles_packed sprites 140 + min(23, trunc((1 − remaining/total)·24)), with the player remap, drawn translucent (0x80) in draw modes 2 and 4.
4. **Flinch:** `[cr+0x40] = 12` (0x4130ea), decremented once per creature update (0x41195d).
   - The sprite is drawn lower by `2*(6 − |c − 6|)/3` px, at most 4 px (0x4137eb).
5. **Horn (0x4353a2):** if the victim belongs to the local player, SFXFAF **Jingle_Horn** ("horn new 01.wav", volume 80) plays.
   - It plays at most once per **10000 ms** (0x2710) of timeGetTime: last time `[0x4bd3cc]`, unsigned compare.
   - **Enumerated:** 0x4353a2 has exactly one caller (0x45bdae), and the string "Jingle_Horn" has exactly one reference (0x4353be). So only creature hits sound the horn; damage to buildings does not.
   - **This horn is the only audible "you are under attack" signal.**
6. **Notification of a per-player controller:** 0x45df57(victimId) calls the controller in the `[0x4bd874]` slot for the victim's player, then 0x45f780. For soldiers this picks a response task. That this object is the AI is [G]; it belongs to the AI dimension.
7. **ManHit:** if the victim is male (0x45a4c4) and **damage > 6**, the sound group "ManHit" (ManHit00–04, volume 30 + random 20) plays at the victim through 0x41289c, which is positional.
8. **Life −= damage** (0x45a2ad(−damage)).
9. **If life reaches 0:**
   - if the victim is local: a graveyard entry (0x414e51) and **message 0x19** with 3000 ms (0xbb8);
   - if victim player < 6: kill statistic 0x41c0c0(victim, attacker);
   - then 0x411203(id, 1), described below.

10. **If the victim survives** (0x45be95–0x45bee3). Here `edi` = victim person+0x174, the task object.
    - **Civilian** (type fails WalkOn 0x100):
      - 0x413106: unless he is already in task **0x31 (49)**, his current task is aborted (0x455973), his movement stopped (0x414756), and task 49 started (0x452e94). Task 49 is presumably flee or panic [G].
      - Then 0x416152(victimPos, victimPlayer) walks **hex rings 1..3** around the victim. Every live human of the same player there that is not WalkOn 0x100 and passes 0x4130f1 also gets 0x413106, so **nearby civilians switch to task 49 too**.
    - **Soldier:** if he is in task **0x18 (24)** (tested by 0x452b78(0x18)), that task is aborted (0x455973) and movement stopped (0x414756). Task 24 is the same state that blocks order 0xe; its meaning is [G], possibly sleeping or eating.
    - The function returns 1 for a survivor and 0 for a death.

**0x411203(id, leaveCorpse=1):**
- It removes the creature's messages (0x45ce9b(player, id, 0xff)) and notifies the AI.
- It places a corpse object: type +0x1d0 if set, otherwise `human_skeleton_%2.2d` with number = game_RNG % 10 + 1.
  - Exception: no corpse for player 4 when `[0x4bcdc7]` == 2 and `[0x4bcdcb]` == 6, which looks like one campaign mission.
- **It plays no sound.** So a combat death plays only the hit sounds above, never Jingle_Death.
  - **Enumerated:** the string "Jingle_Death" has exactly one reference, at 0x45c1b0 inside the starvation path. So no other code path can play it.
- By contrast, a **starvation** death (0x45c114, life −1) posts message 0x19 and plays **Jingle_Death** for local creatures (0x45c1aa).

### 5.1 Overview-map markers (0x410d92)
- A 30-slot ring buffer of {kind, x, y, time}.
- Each marker lives **1500 ms** (timeGetTime). Its radius is `(100 − p)/10` px, shrinking from 10 to 0, where p is the percentage of life elapsed.
- **Colour:** kind 2 uses the red at `[assets+0x28c]`; other kinds use `[+0x288]` (white [G]).
- **Every caller of 0x4406e8, enumerated:**

  | Caller | Kind | Event |
  |---|---|---|
  | 0x42e83e | 0 | group select |
  | 0x434c33 | 0 | group move |
  | 0x434d45 | 0 | civilian move |
  | 0x43b071 | 0 | |
  | 0x43b0ac | 1 | |
  | 0x45bd82 | **2** | hit |

  So **red markers come only from creature hits**.
- These match the manual's overview circles [M p.37]: white for selected or destination, red for battle. The "pulsing" is simply a new marker posted on every visible hit.

### 5.2 Messages
**Message table** 0x4b0c10: 0x38-byte records {lib, text, sprite, …, category at +0x34}. The message-window filter is `[win+0x328] & category`.

| Type | Text | Sprite | Category | Posted? |
|---|---|---|---|---|
| 24 | lib0 168 "<point attacked>" | 193 | 8 | **no site in Build 227** |
| 25 | lib1 3 "%s, %s, has died" | 194 | 1 | yes, on local deaths (combat and starvation) |
| 26 | lib0 170 (attitude changed) | 292 | | |
| 27 | lib0 171 (tribe left this world) | | | |

- None of the 23 calls to 0x45d1bf, 0x45d01b and 0x45d0e8 passes 0x18, and 0x45ce9b is a remover, not a poster.
- **Speech-bubble feedback** (lib5 creat_feedback) has 50 "is attacking an enemy" and 51 "is attacking an enemy building". Where they are shown is [G], probably the settler window's activity line.

### 5.3 Attack animation sounds (z_animation_descriptions + event switch 0x41418b) [R]
- **Event 101** plays the animation's EventSound at the creature (0x41289c).
- **Events 134, 135 and 136** call 0x45ae9e with 0xf, 0x10 and 0x11: the melee-strike, arrow-release and pike-strike hooks.

| Animation | Frames, Speed | Events |
|---|---|---|
| Attack_Infantry (swordsman) | 11 frames, Speed 12 | **Event 8 101** (sound "Infantry", group Infantry00–04, volume 40 + rand 20) then **Event 9 134** (strike) |
| Attack_Archer | 26 frames | **Event 8 135** (release) then **Event 9 101** ("Archer", volume 40 + rand 20) |
| Attack_Pikeman (spearman) | 9 frames | **Event 2 136** only, **no EventSound**: the spear thrust is silent |

- "BluntSpear" (volume 100) is used only by `BaseCharacter_Work_Prick_*` (6 directions, a work animation), never by an attack.
- **Building destroyed:** BuildingDown (80 + 20) plays positionally at 0x418639.

### 5.4 Sound-group playback (0x463a8f) [R]
- The sound is skipped if `[0x4bcb58]+0xc > 10` or the group's cooldown is above 0. `[0x4bcb58]+0xc` is the number of simulation steps per 83 ms, i.e. the game speed; see Conventions.
- It is also skipped if `UI_RNG(100) > factor` (a per-group probability field).
- The entry is `UI_RNG(count − 1)`, which gives 0..count−1.
- **Volume** = (vol + UI_RNG(var − 1)) · master / 100, clamped to 0..100. With ManHit's 30/20 that gives 30..49 before master volume.
- **Positional playback** (0x435c79) only plays when the cell is inside the view rectangle `[view+0xb2..0xb8]`, so off-screen fights are silent.
- **Per-creature voice** (0x435486): male (id % 11)·2, female 0x16 + (id % 5)·2.

---

## 6. Diplomacy gate and defence mode [R]

### 6.1 Attitude
The attitude is 0..100, stored at `[rec(a)+0x194 + b*4]`.

| Function | Effect |
|---|---|
| 0x41c0fa | status: ≥ 70 friendly (2), 31..69 neutral (1), ≤ 30 hostile (0); self 3; invalid −1 |
| 0x41c270 | 1 iff hostile |
| 0x41c251 | buttons set the attitude to 30, 50 or 70 |
| 0x41c1f9 | adds a delta, clamped to 0..100 |

- Agrees with the manual: you must set hostile before you can attack, and being struck makes the victim hostile to the striker [M p.34-35].

### 6.2 Defence mode (the "alarm bell")
- **Button:** house button 11046 (sprite 153) appears for own built houses with type flag 0x80 (0x44c966).
- **Click** (0x44a864): issues house order 0x23 and **always** plays Jingle_CivilDefense.
- **Toggle:** 0x41a10c flips house flag 0x20. Turning it off first ejects the shelter chain at +0x50 (0x41a033).
- **0x417a42(house, on):**
  - It aborts for a built house with type flag 0x40 (0x419e3d).
  - It handles the door cell, then **hex rings 1..29** around it (loop `< 0x1e`), restricted to cells in the same region (0x41c911) as the door.
  - It affects the owner's humans that are **not WalkOn 0x100**, so soldiers are excluded.
  - **On:** task 14 (go and take shelter) through 0x455854(house), unless already in state 14.
  - **Off:** 0x455559 for those sheltered in that house (0x41a066).
- **House info line** (0x44f124): text 0x144 | !(flags & 0x20), so 324 "Defence mode activated" when on and 325 "deactivated" otherwise. The button tooltip is lib0 322 "Toggle defence mode".
- **Indicator:** 0x44f16c draws sprite 237 (43×40, presumed bell [G]) at (50, 220) or (50, 380) while it is active.

---

## 7. What the manual says (paraphrased)
- **[M p.18]** People die in two ways, hunger or enemies. Life force drains from hunger or wounds and comes back slowly. **[M p.39]** Life force at zero means death.
- **[M p.28]** A warehouse can be defended. When the alarm bell rings, nearby Vikings run in and shoot arrows; archers are much more effective.
- **[M p.31]**
  - Soldiers act only on direct orders.
  - They attack nearby enemies by themselves, defend themselves and join nearby fights.
  - There are three soldier types and two promotions (2 gold each), plus equipment.
- **[M p.32]** Provisions are beer. Discharge keeps the equipment in the barracks. Also covers the defence tower and the alarm bell.
- **[M p.34-35]** Attitudes are hostile, neutral or friendly. Being attacked makes the victim hostile. You must set hostile before attacking. The Graveyard statistic.
- **[M p.37]** Overview circles: flashing white for selected, pulsating white for destination, pulsating red for battle.
- **[M p.39-40]** The selection heart is in the tribal colour. Box selection. The character window shows the name and the heart.
- **[M p.44-45]** Controlling soldiers:
  - box select, or double click for all of the same type (the manual's example names a class and rank);
  - Ctrl+0..9 makes groups and a number selects one;
  - Space opens the menu for several soldiers;
  - ring entries are Go to (also right click on the overview map), Sleep, Eat, Stop and Assign workplace;
  - right click on a building sends soldiers in;
  - attack needs a hostile attitude and is a right click on an enemy or an enemy building. Soldiers pursue until the enemy is out of range or the fight is decided.
- **[M p.47]** "Change Defence Mode" is for the warehouse and main warehouse only.
- **[M p.48-49]** The barracks shows name, life force and trade, plus attack strength, defence, attack radius, observation radius and beer.
- **[M p.51]** Defence and attack tactics.
- **[M p.52-53]** Keys: Space opens the menu; o, b, w, a, g, m; CTRL-1..6 makes a group; Shift-1..6 adds; 1..6 selects.
- **[M p.54]** Soldier values table, matching 4.1.

**docs/GAME_RULES.md "Army and defence" and "Other tribes":**
- **Consistent with code:** the three kinds, ranks I–III, the attack/defence table, the reaches 1/2/8–12–18, being struck makes you hostile, and the beer.
- **Unsupported:** the claim that a tower shoots "farther and harder for each archer or villager inside" is not examined here.
- **Page cite:** the [M p.70-71] citation for the table does not match this dump (p.54).
- **Alarm radius:** GAME_RULES' "within earshot" is concretely the door cell plus hex rings 1..29, same region (6.2).

## 8. Manual against code: contradictions
1. **Groups:** the manual says Ctrl+0..9 [M p.44-45]. Code has **6 groups on keys 1..6 only**, which is what the manual's key page says [M p.52-53].
2. **Double click:** the manual implies type and rank ("class I"). Code matches **class only (any rank)**, limited to **hex distance ≤ 20** from the clicked soldier, and ends with click_fail.
3. **Aggressive/Defensive mode** strings exist (lib0 289/290; commands 11027/11028; orders 0x14/0x15) but are **unreachable**. Every soldier keeps stance 1, the search at guard range.
4. **"Under attack" message:** type 24 "<point attacked>" exists but is **never posted**. Only the horn (10 s throttle) and red overview markers signal attack.
5. **Defence mode:** the manual limits it to the warehouse and main warehouse [M p.47]. Code offers it for any own built house with type flag 0x80. Which house types have 0x80 is not checked here; the tower may also have it.
6. **Spearman sound:** none at the swing (no EventSound). Archers and swordsmen have one.

## 9. Cross-dimension leads
- **Attack tasks:** task 43 (attack creature) and 44 (attack building) are entered from orders 0xe and 0xf. The damage computation and hit chance live in the melee caller 0x45b323 and the arrow impact 0x431b71. Task 45 comes from order 0x10.
- **Auto-engage:** the idle guard-range search 0x45920e → 0x4555ab(person, guardRange).
- **AI reaction to hits:** 0x45df57 → 0x45f780 (task through 0x46147d).
- **Arrows:** the particle and projectile at 0x431b71. Blood particle type 3 is at 0x431f55.
- **Graveyard:** 0x414e51 copies the person's name string (person+0x2c8, via 0x498460) into the entry and writes a terminator at +0x24, a 36-character limit [G that it is the name]. Kill statistic: 0x41c0c0.
- **Civilian panic:** task 49 (0x413106) and the 3-ring spread 0x416152. Soldier wake from task 24.

## 10. Open items

### 10a. Needs in-game observation, or behaviour beyond this dimension
- **Blood particle lifetime "2000":** whether it is ms or ticks. Time the blood splash in-game.
- **Creature-update rate:** whether one creature update (flinch decrement) is exactly one 83 ms step, and the unit of the animation `Speed` (12). Time a flinch, or one attack animation cycle, at speed 1.
- **What the 'guar' landscape list `[0x4bd068]` is**, and what task 45 does to it. Right click an enemy signpost or post with soldiers selected.
- **Double click:** whether the trailing click_fail is audible as an error. Double click a soldier and listen.
- **Tasks 49 and 24:** what they mean (flee? sleep or eat?). Hit a civilian, and hit a sleeping soldier.
- **Sound gate:** sound groups are skipped when `[0x4bcb58]+0xc > 10` (steps per 83 ms). Confirm that unit sounds stop at very high game speed.

### 10b. Static follow-ups not done in this pass
- **Sprite 237:** whether it is a bell. View vg_gui_icons frame 237.
- **The per-group "factor" field in 0x463a8f:** which field it is (the SFX record has only name, path, volume and random-add).
- **Type flag 0x80:** which house types carry it, which decides who gets the defence-mode button. Read the houses.cif type flags.
- **0x43b071 / 0x43b0ac marker posts:** what triggers them.
- **lib5 50/51 "is attacking …":** where they are shown.
