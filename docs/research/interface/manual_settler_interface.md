REPORT: Cultures Manual.pdf, what it says about the settler interface

Source: D:/GOG Games/Cultures/Manual.pdf. It has 80 pages, was made with Acrobat Distiller 4.05 and is the GOG re-layout of the 2000 English manual.

PAGE NUMBERS: "p.N" below means PDF page N. The number printed on each page matches the PDF page. The contents listing (PDF pp.4-9) uses an older pagination that is wrong for this file. For example it puts 14.4.5 at 52, but it is on pp.39-41. It puts the technology chart at 80, but it is on pp.70-71.

== 0. What the manual contains, and what it does not (verified) ==
- It has NO screenshot of any in-game GUI window. There is no character window, no Change Trade list, no technology chart window, and no full-screen HUD.
- I checked every large embedded image by eye: pp.1, 3, 9, 10, 11, 13, 17, 51, 53, 72 and 73 are cover art, character art or decoration.
- The one in-game picture is a 1342x299 banner strip repeated at the bottom of pp.54-69. It shows a cropped village scene (tents, houses, soldiers, animals) inside a metal frame. No HUD is visible.
- The manual gives NO pixel sizes, NO proportions of the 800x600 screen, and NO window dimensions. All layout below is relative wording only.
- What it does contain is the game's real button art. Each section heading has its round gold button icon embedded as a small bitmap. I extracted these (see section 7).
- The technology tree on pp.70-71 is a vector print diagram, not a picture of the F8 window.

== 1. General in-game screen layout ==
Sources: p.32, p.37, p.38, p.39 and p.41.
- Menu bar (14.2, p.32): two round buttons at the top left of the screen, plus a bar of buttons running down the left-hand edge. The manual does not say which functions are the two round ones.
- Functions reachable from the menu bar (pp.33-37):
  - Build house (14.2.2). It has no icon in the manual.
  - Observation window (14.2.3), Main menu F2 (14.2.4), Help F1 (14.2.5), Mission briefing (14.2.6), Diplomacy F5 (14.2.7).
  - Statistics F6 (14.2.8), List of characters F7 (14.2.9), Technology chart F8 (14.2.10), Overview map F10 (14.2.11).
  - All of these icons are 39x39.
- Buttons are always gold, or have a golden border (14, p.32).
- Every window has two buttons at its top-right corner (14.2.1, p.32):
  - an "x" close button (icon 19x19);
  - next to it, a move button showing crossed double-headed arrows (19x19). You drag it with the left button held.
- Right-click or ESC closes any window (p.32). The key table on p.52 adds that ESC does not close the character or building window.
- Messages (14.3, p.38):
  - Small flags at the top left of the screen. Hovering one shows the message as a tooltip. Left-click centres the view on the sender, selects it and opens its window. Right-click dismisses it (which means "no" for a question).
  - Urgent questions also open a dialog box.
  - Three filter buttons (People, Work, Buildings) also sit at the top left. Each has a small gold circle on its left that shows a green tick when the filter is on.
  - The tick-on-gold-circle sprite is the 18x17 image on p.36. It is also used in the Statistics window's value boxes (p.35).
- Overview map (14.2.11, p.37):
  - A small map at the bottom left, toggled with F10. A white outline marks the current view.
  - Six toggle buttons (19x19 each): people, soldiers, animals, buildings, roads, signposts. Each is green when on and red when off.
- Tooltips (14.1.2, p.32) appear next to the mouse arrow.
- Character window (14.4.4.2, p.39): it opens automatically at the BOTTOM RIGHT of the screen when a character is selected.
- Selection marker (14.4.2 and 14.4.4.1, p.39): the selected settler flashes slightly and shows a heart in the tribe colour above his head. How full the heart is shows his life force.
- Hover tooltip on a settler (14.4.1.3, p.39):
  - His outline flashes, and so do his dwelling, spouse, workplace and children.
  - Under the mouse arrow appear his name, current trade and training status.

== 2. The character window (14.4.5, pp.39-41) ==
The manual describes the window of a working man. Women's and children's windows contain a subset. Items are listed in the order the manual places them, top to bottom:
1. Top right: an "x" close button (14.4.5.1, p.40). Closing the window also deselects the character (14.4.4, p.39).
2. Minimise button (14.4.5.2, p.40): shows two small window frames, icon 19x19 (p40_x146). Hotkey M (p.52).
   - Minimised, only the mini-view remains, showing name, trade and the four needs: food, sleep, conversation, religion.
   - Clicking the button again restores the full window.
   - The manual does not say exactly where the button sits; presumably it is next to the x.
3. Mini-view, TOP LEFT (14.4.5.3, p.40): a small live view of the character doing his current task.
   - Left-click jumps the camera to him.
   - Right-click opens his action menu (14.4.6 on p.41; the note on p.40 calls it the function bar).
4. Name and life force (14.4.5.4, p.40): to the RIGHT of the mini-view, the name sits beside a coloured heart for life force.
5. Trade and training progress (14.4.5.5, p.40): BELOW the life force.
   - Shows the current trade's name and a progress bar for training.
   - For a master, a small crown appears in front of the trade name and the bar is completely filled in green.
6. Personal status and bonus objects (14.4.5.6, p.40): the next area down, shown as a row of symbols:
   - whether he has a workplace, is married, or lives in a dwelling;
   - which bonus objects he owns (from 11.8, p.21: dwelling, furniture, crockery, oil/sacred fire, wooden tool, iron tool, shoes).
   - Things he could have but lacks are dark grey; things he has are lit.
   - Objects that wear out sit above a small bar that moves into red as they wear.
7. Current information (14.4.5.7, p.40): text lines BELOW the mini-view.
   - They describe what he intends and what he is doing.
   - They also show how often he has worked and eaten in the last hour.
8. Master craftsman's certificates (14.4.5.8, p.40): a box that opens below that, listing every certificate he holds. When the list is too long, two arrows appear for scrolling up and down.
9. Needs and characteristics (14.4.5.9, pp.40-41): one row per need, four rows in all (food, sleep, conversation, religion). Each row, left to right:
   a. Need level (14.4.5.9.1): a coloured bar on the left. When it reaches the red area the settler feels the need.
   b. Bonus objects (14.4.5.9.2): icons of the bonus objects that affect this need. Owned ones are lit, missing ones dark grey.
   c. Characteristic value (14.4.5.9.3): ten round dots to the right. Gold dots count the points, 0 to 10.
      - Pairings, from 11.7 on p.20: Strength–food, Stamina–sleep, Rhetoric–conversation, Piety–religion.
   d. "+" button (14.4.5.9.4): raises that characteristic by one when bonus points are available. The available points are shown under "Religion" (wording from p.41).
   - If his trade needs no conversation or religion, those rows turn grey and their values stay fixed (note on p.41; also p.19 and p.20).
10. Function bar at the BOTTOM of the window (14.4.5.10, p.41): only the buttons that apply are shown. Icons are 19x19:
    - Jump to character (no icon in the manual; same as left-clicking the mini-view).
    - Rename (p41_x150, "xg"-like glyph): a cursor appears after the name at the top; type and press RETURN.
    - Jump to workplace (no icon in the manual).
    - Jump to dwelling (p41_x151, house).
    - Jump to spouse (p41_x152, two rings).
    - Observe character (p41_x153, eye): the camera follows him. Toggled off by pressing again or by deselecting.

Not settled by the manual:
- Whether the certificate box and the needs panel are always visible or open on demand. The p.40 wording "box that opens below" allows either.
- Exact pixel positions or sizes.

== 3. Action menu (14.4.6-14.4.7, pp.41-42) ==
- Opened by right-clicking the settler, or right-clicking the mini-view. SPACEBAR also opens it (p.52 and p.45).
- Its buttons form a CIRCLE around the character. Only buttons that apply are shown. Right-click cancels.
- Buttons for a working man (icons 30x30, matched to their headings by eye on p.42):
  - Go To (14.4.7.1, p.41): no icon in the manual. Hotkey G. Reachable spots light up. Right-clicking the map also sends him.
  - Assign Workplace (14.4.7.2, p42_x157, hammer): hotkey A. Suitable buildings light up; left-click one. The same command sends a settler to the school or the barracks.
  - Take Away Workplace (p42_x158, crossed-out hammer).
  - Set Centre of Working Area (p42_x159, "!" in a dotted ring).
  - Indicate Working Area (p42_x160, "?" in a dotted ring): the area lights up and its centre shows a flashing arrow.
  - Change Trade (p42_x161, ring of small circles around one): hotkey B (p.52).
  - Assign Dwelling (p42_x162, house): hotkey W.
  - Take Away Dwelling (p42_x163, crossed-out house).
  - Look for Spouse (p42_x164, rings).
- Women (p.43): Give birth to a boy (p43_x169, male sign) and Give birth to a girl (p43_x170, female sign).
- Contractor (p.43): Construct building (p43_x171, hammer and house, 39x39 rather than 30x30).
- Scout (pp.43-44): 4-arrow icon p43_x168, beside the 14.4.10 heading and probably Go To; Sleep x175; Eat x176; Stop x177; Signpost x178; Clear forest x179.
- Merchant (p.44): assign trading post x180/x181 (19x19, "1"/"2") and x182 (30x30); delete post x183; modify agreement x184.
- Soldier (p.44/45): 14.5 heading icon x185 (double arrow); Assign workplace x189 (hand); Attack x190 (crossed swords).
- I confirmed the pp.43-45 pairings by viewing the rendered pages, except the x185 double-arrow icon, whose exact function the text does not name.

== 4. Change Trade list (14.4.7.6, p.42, verified text) ==
- A LIST opens showing every trade this settler may take.
- His CURRENT trade is in GOLD letters.
- Trades he holds a master certificate in have a small CROWN next to them.
- Trades he lacks the experience or training for are left out of the list entirely, not greyed.
- Ordering: the list shows which trade builds on which. An advanced trade is inserted one or two rows BELOW the trade it is based on.
  - The manual's example: master woodcutter, then wooden toolmaker, then spearmaker.
- Left-click a trade to choose it. For most trades you can then assign the new workplace straight away (Assign Workplace).
- Other lists described as the same kind of list:
  - the contractor's building list (14.4.9.1, p.43);
  - the Build House menu, which also has Build road and Dig for water rows (14.2.2, p.33);
  - the school's trade list (14.6.7.2, p.48): trainees on the left, trades on the right, mastered trades in gold, and a progress bar under each trainee.
- Rules that affect the list (11.10.3, pp.22-23):
  - Any settler can take the simple trades: contractor/builder, woodcutter, huntsman, farmer.
  - The first master in a trade unlocks the next trade and its building.
  - Changing trade before mastering the current one loses the experience (note, p.23).
  - Each certificate earned by working gives one bonus point; school training gives none.
- Ordering data for the tree, from the pp.70-71 print chart. Left column (simple trades and buildings): Contractor, Fisherman, Scout, Barracks, School. Chains:
  - Clay-worker → Iron miner / Potter / Stone.
  - Dwelling tent → House for two families → House for three families.
  - Woodcutter → Wooden toolmaker → Spearmaker / Joiner / Bowmaker → Defence tower.
  - Huntsman → Shepherd / Shoemaker → Weaver / Tanner.
  - Farmer → Well / Fruit collector / Miller / Mushroom collector, with Miller → Baker → Brewer and a branch to Druid.
  - Iron line → Iron smelter → Toolsmith / Armourer / Weaponsmith; Gold digger → Goldsmith.
  - Carrier → Merchant; Supply tent → Warehouse.
  - The connecting lines across the page break are partly ambiguous. p.37 states that the armourer needs masters in clay gathering, iron mining and iron smelting.

== 5. Technology chart window (14.2.10, F8, p.37) ==
- The button is 39x39 with two gears (p37_x129).
- It lists every trade and building available in the current mission:
  - ones already available are lit;
  - ones not yet unlocked are dark and shown in brackets.
- It shows which trades lead to which advanced trades.
- Left-clicking a trade or building opens a help window about it (note, p.37).
- No layout, scrolling or size information is given.

== 6. Related windows and hotkeys ==
- List of characters (F7, 14.2.9, p.36):
  - Characters sorted alphabetically by name, with their current activity and food/sleep status.
  - Top row of filter buttons, which combine. Each is green when on and red when off:
    - Men, Women, Children, Soldiers;
    - a Trade selection list with an "x" reset;
    - a Master-certificate selection list with an "x" reset;
    - Single, Unemployed, Homeless, Hungry, Childless, Bonus points available.
  - Left-clicking a row selects that character, closes the list and centres the view on him.
- Building window (14.6.3, pp.45-46): x at the top right; mini-view; name; condition bar below the name; a people box at the bottom; function bar (jump, online help, demolish x194). Workplaces add incoming (<) and outgoing (>) storerooms and a production quantity of 0-9 or infinite (pp.46-47).
- Hotkeys (p.52; I re-checked the key-cap images at 200 dpi):
  - P pause, L speed up, Z zoom, 9/0 and mouse wheel tilt, H build house, S build road, ESC close.
  - F1 help, F2 main menu, F7 character list, F8 tech chart, F9 quick save, F10 overview map, Tab tooltips for all beings, Alt+F4 quit.
  - With a character selected: SPACEBAR opens the action menu, O jumps to the selected object, B change profession, W dwelling, A workplace, G go to, M minimise character window.
- Inconsistencies inside the manual, reported as found and not resolved:
  - Build house is "(B)" in the p.33 heading but H on p.52 and in the contents listing, and p.52 gives B to Change profession.
  - The p.52 key caps show F4 for Load, Save AND Statistics, while the body text says Load F3 (p.33), Save F4 and Statistics F6 (p.35).
  - ESC closes "any window" on p.32 but excludes the character and building windows on p.52.

== 7. Images produced (scratchpad only, nothing written to the repo) ==
- Rendered pages (130 dpi; pp.3, 9-11, 13, 17, 32-48, 51-55, 68-73):
  (scratch analysis, not kept)
  The most useful are p32, p37, p39, p40, p41, p42, p44, p45, p52, p70 and p71.
- Button icons extracted at their embedded native size, named p<page>_x<xref>_<w>x<h>.png:
  (scratch analysis, not kept)
- Labelled contact sheet of those icons at 3x:
  (scratch analysis, not kept)
- In-game banner strip:
  (scratch analysis, not kept)
- Key caps at 200 dpi:
  (scratch analysis, not kept)
  (scratch analysis, not kept)
- Full text dump with page markers:
  (scratch analysis, not kept)

GUESSES, not verified:
- The embedded icon sizes may be the game's native sprite sizes and are worth matching against BMD frames:
  - 39x39 for menu-bar buttons;
  - 30x30 for action-menu buttons;
  - 19x19 for small window buttons (x, move, minimise, function bar, map toggles);
  - 31x31 for the grey diplomacy attitude icons;
  - 55x60 for the soldier portraits on p.54;
  - 18x17 for the green-tick checkbox.
  They could have been rescaled for print, and the 39x39 crops include a thin cream manual margin at the corners.
- The Change Trade icon (30x30) and the tech chart icon (39x39, gears) look similar and may come from related sprites.
