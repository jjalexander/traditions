manual-rules =====
# Cultures (2000) job system: what the manual says, its rules and UI, plus a check against the game data

I left the repo untouched (`git status` is clean). Every working file is in the scratchpad (scratch analysis, not kept).

## 0. Sources and conventions
- **Page numbers.** "p.N" is the footer printed on the page, and it equals the PDF page index; I checked this with `pdftotext -f N -l N`. The table of contents (TOC) in the manual has stale page numbers: Trades is listed at p.26 but sits on p.22, and the chart is listed at p.80 but sits on pp.70-71. The TOC's appendix numbering also differs from the body: the body numbers the trades without a workplace 16.5.x, and the chart has no section number. `VIKING_CULTURE.md` already uses the footer numbers.
- **Chart and keyboard pages.** The technology chart (pp.70-71) is drawn as vector paths with its text turned into outlines, so `raw.txt` and `manual.txt` (manual text dump, scratch analysis, not kept) contain none of it. The keycap glyphs on p.52 are also garbled in the text layer. I rendered these pages with the Windows.Data.Pdf API. Images:
  - (scratch analysis, not kept)
  - (scratch analysis, not kept)
  - Zoomed crops: page_070_spear.png, page_070_carrier.png, page_070_clay.png, page_071_mid.png, page_052_keys.png and page_052_keys2.png (scratch analysis, not kept).
  - Renderer: (scratch analysis, not kept)
- **Data cross-check, which is outside my area.** I printed these with `tools/cultures_archive.py --show` (read-only) into (scratch analysis, not kept):
  - `tribes.txt` (scratch analysis, not kept)
  - `jobdescription.txt` (scratch analysis, not kept)
  - `creatures.txt` and `houses.txt` were already there (scratch analysis, not kept).
- **Labels.**
  - [M] is the manual.
  - [D] is game data.
  - [G] is my guess or inference.

## 1. Trade rules [M]

### Allocation
- **11.10.1 (p.22).** A man works only after you give him a trade. The trades he can take depend on his own experience or training, and most trades need training.
- **11.10.3 (p.22).** Some trades need nothing and any Viking may take them; the manual names building, woodcutting, hunting and farming as examples. At the start of a mission only these simple trades can be given. They are the knowledge base for the advanced trades, and the appendix chart shows what each trade needs.
- **Women (11.9, p.21).** Women never take a trade.
- **Children.** No trades are mentioned for children.

### Personal versus tribe-wide prerequisites
- **Personal.** A Viking may take an advanced trade only if he himself holds the master certificate of the trade it is based on.
  - **11.10.3.1.3 (p.23).** Example: a man who is only a master huntsman cannot become a wooden toolmaker, but he could become a shepherd or a shoemaker.
  - **14.4.7.6 (p.42).** A trade that is missing from his Change Trade list means he lacks the experience or training for it.
- **Tribe-wide trades.**
  - **11.10.3.1.3 (p.23).** The first Viking to earn a certificate makes the next trade available. Example: the first master woodcutter opens wooden toolmaking; he may take it himself because his certificate proves the experience. The first master wooden toolmaker then opens joinery and spearmaking.
  - **14.2.10 (p.37).** Example: before anyone can be an armourer there must be masters in clay gathering, iron mining and iron smelting. The first master iron smelter opens armourer, toolmaking and swordmaking.
- **Tribe-wide buildings.**
  - **11.10.3.1.4 (p.23).** Once a trade is available, its workplace can be built; for the wooden toolmaker that is the carpenter's workshop.
  - **11.10.4.1 (p.23).** Only workplaces opened beforehand by the needed certificate can be ordered. Contractors build them.
- **Not stated [G].** The manual never says whether a master made at school satisfies the personal prerequisite for the next trade in the chain.

### Apprenticeship and experience
- **11.10.3.1 (p.22).** A man starting a new trade must first learn it, and gains experience the whole time he is working.
- **11.7.2 (p.20).** Experience in a trade grows "as time passes" while he practises it.
- **11.10.3.1 NOTE (p.23).** If you give him a new trade before he masters the current one, he loses all the experience gathered in it. Only a certificate keeps knowledge permanently.

### Master craftsman's certificate
- **11.10.3.1 (p.22).** Once he has enough experience he gets a certificate in his current trade and keeps it for life. On the map he then wears a master craftsman's hat.
- **11.10.3.1.1 (p.22).** A master is more productive: more goods from the same raw material in the same time. Wooden or iron tools add to this.
  - Also stated in 11.10.4.2.2 (p.24), 11.8.5.1 and 11.8.5.2 (p.21).
- **Character window (14.4.5.5, p.40).** A master has a small crown before his job title, and his progress bar is completely filled in green.

### Bonus points
- **11.10.3.1.2 (p.23).** Each new certificate earned by practising a trade gives one bonus point.
- **11.7.2 (p.20).** Bonus points come when experience passes a threshold. The manual's examples are finishing a training course and receiving a certificate, or having worked long enough at the trade.
- **11.7.2 (p.20), spending points.**
  - The player spends points on four characteristics, each paired with a need: strength (food), stamina (sleep), rhetoric (conversation) and piety (religion).
  - Each characteristic has at most 10 points; at 10 the matching need barely exists.
- **School gives no bonus points.** 11.10.3.2 (p.23), 11.11.4 (p.28).

### School
- **11.10.3.2 (p.23) and 11.11.4 (p.28).**
  - The first master of a trade symbolically leaves his knowledge in the school.
  - Up to 3 Vikings can study at once, each told which trade to learn.
  - Any trade with at least one master already in the tribe can be learnt, even if the student lacks the usual background.
  - Students leave as masters after a short time.
- **School as workplace.**
  - 14.4.7.2 (p.42): Assign Workplace sends a Viking to school (or to the barracks).
  - 14.6.7.1 (p.48): the student walks there and reports when he arrives. If he gets hungry or tired he leaves briefly.
- **School window (14.6.7.2, p.48).** See section 2.
- **Cost (16.3.25, p.63).** 3 wood, 1 wheat, 2 stone.
- **Start building.** The chart puts School in column 1 [M p.70]. [D] `StartHouses "school_house"`; the school house has `NumberOfWorkers 3`.

### Workplaces and assigning workers
- **11.10.2 (p.22).**
  - Almost every trade has its own workplace, and one or more Vikings can work in each.
  - The player chooses which worker goes where.
  - A worker with no assigned workplace does no work.
  - Keep the distances between workplace, dwelling and store short.
  - Bakers with no bakery just idle.
- **Workplace capacity (11.11.2, p.27).** Each workplace holds 1 to 3 workers, and some also take carriers.
- **Shields (11.11.2.1, p.27).** A square shield in front of the building for each worker, a round one for each carrier.
- **Assign Workplace (14.4.7.2, p.42).** Suitable buildings light up and you click one.
- **Take Away Workplace (14.4.7.3, p.42).** Removes his workplace.
- **After Change Trade (14.4.7.6, p.42).** For most trades you can then assign the new workplace automatically.
  - The text supports only this much: an assign-workplace step follows the trade change. It does not say the game picks the building.
- **Contractors (11.10.5.2, p.25).** They find building sites on their own. They can also be given a particular site as their workplace, which sets priority or sends them to repair.
  - Also in 15.13 (p.51).
- **Scouts (14.6.8.1.2, p.48).** Scouts have no workplace and cannot be given one.

### Several workers per workplace
- **11.10.4.3.2 (p.24).** In some workplaces several workers help each other and are much more productive. The appendix lists worker and carrier counts per building.
- **15.8 (p.50).** Where carriers are not allowed, another Viking of the same trade can help instead.
- **15.11 (p.50).** A tip: often one worker making several products in turn beats staffing every workplace.

### Production quantity
- **11.10.4.3.3 (p.24).**
  - The default is infinite.
  - You can instead set 1 to 9 items.
  - When the count is reached the worker stops and tells you he has finished.
- **14.6.5.3 (p.47).**
  - The range is 0 to 9 or infinite, shown as a horizontal 8.
  - The worker contacts you when done, and you either let him continue or give him a new task.
- **NOTE (p.47) and 15.11 (p.50).** The intended use is chaining one man through several trades, for example woodcutter, then wooden toolmaker, then joiner. Other suggested pairs are huntsman and shoemaker, and miller and baker.

### Centre of the working area
- **11.10.4.4 (p.24).**
  - Most trades let you set the centre exactly.
  - Gatherers search outward from it for the nearest resource.
  - Building-based workers fetch raw materials within that area, so the centre can pick a particular miller or store.
  - For carriers it sets where goods are fetched from.
- **Action menu (14.4.7.4 and 14.4.7.5, p.42).** "Set centre" and "Indicate working area"; the second shows the centre as a flashing arrow.
- **Druid (11.11.5, p.28).** The centre chooses which houses get their Sacred Fire lit.
- **Appendix.** Every workplace row says the centre can be set.

### Special trades
- **Civilians (11.10.5.1, p.25).** They have no trade.
- **Civilian as a selectable trade (13.2.2 NOTE, p.31; 14.6.8.1.2, p.48).** To recruit a carrier you first give him another trade, for example civilian, or he will work in the barracks as a carrier. Scouts too need another trade first.
- **Contractors (11.10.5.2, p.25; 16.5.1, p.68).**
  - They build buildings and roads, dig for water and repair.
  - They fetch materials by themselves and do not coordinate with each other.
- **Carriers (11.10.5.3, pp.25-26; 16.5.4, p.69).**
  - At a workplace they fetch raw materials and take finished goods to the nearest store.
  - At a store they collect goods outward from the working-area centre.
  - At the barracks they bring in equipment.
- **Merchants (11.10.5.4, p.25; 16.5.2, p.68).**
  - Each moves up to 10 items between exactly two stores, his trading posts.
  - Merchants can trade with friendly tribes.
- **Scouts (11.10.5.5, pp.25-26; 16.5.3, p.69).**
  - They are controlled directly.
  - They explore, clear fully grown trees and build signposts.

### Needs that depend on the trade
- **Conversation (11.6.3, p.19).** In some jobs a man can do without conversation, and that need is frozen.
- **Religion (11.6.4, p.20).** The same for religion. The text misprints it as "conversation".
- **Character window (14.4.5.9.1 NOTE, p.41).** Needs the current trade does not use are shown grey and their values frozen.
- **15.14 (p.51).** Advanced trades need to pray.
- **Per-trade needs, from the appendix "REQUIREMENTS" rows:**
  - **Food and sleep only:** farmer, fisherman, woodcutter, huntsman, clay-worker, stonemason, wooden toolmaker, merchant, scout and carrier. Contractors have no needs row.
  - **Plus conversation:** baker, iron miner, iron smelter, gold digger, tanner, joiner, miller, fruit collector, mushroom collector, shepherd, shoemaker, druid, potter and weaver.
  - **Plus conversation and religion:** bowmaker, brewer, goldsmith, armourer, swordmaker (weapon smith), spearmaker and toolsmith.

### Unemployed
- **14.2.9.4.2 (p.36).** In the F7 filter, "unemployed" means a Viking without a trade or without a workplace.

### Appendix worker and carrier counts (16.3, pp.55-67)
| Building | Workers | Carriers |
|---|---|---|
| Farm, fisherman's tent, woodcutter's tent, huntsman's tent, clay-worker's tent, stonemason's tent, iron mine, gold mine | max. 3 | none |
| Fruit farm, mushroom collector's hut, shepherd's hut | 1 | none |
| Mill | 1 | 1 carrier |
| Every other workshop | 1 | max. 1 |
| Supply tent | none | max. 3 |
| Warehouse | none | max. 5 |
| Main warehouse | none | 5 |
| Barracks | none | max. 3 |
| Well | none (produces by itself) | none |

- The defence tower takes at most 3 archers (p.65).
- [D] cross-check from the `NumberOfWorkers` field in `houses.txt`:
  - Agrees with the manual: shepherd, fruit and mushroom huts 1; gathering tents and mines 3; stores 3/5; school 3; tower 3.
  - Barracks is 5, which agrees with p.31 and not with p.60.
  - Weaving mill (`webmill_house`) is 3, while the manual says 1 weaver.
  - [G] Houses with no `NumberOfWorkers` are presumably 1.
  - The `Inhabitant` field lists each house's trainee and master job numbers. No carrier job appears for any workshop, so carrier eligibility comes from somewhere else.

## 2. Job UI [M]

### Character window (14.4.5, pp.39-41)
- **Minimised view (14.4.5.2, p.40).** Shows only the name, trade and the four needs.
- **Trade and educational progress (14.4.5.5, p.40).** The current trade and a progress bar sit below the life force. A master gets a crown before the title and a full green bar.
- **Personal status (14.4.5.6, p.40).** Symbols show whether he has a workplace, a spouse, a dwelling and bonus objects. What he has is lit; what he lacks is dark grey.
- **Current information (14.4.5.7, p.40).** Running messages describe what he intends and is doing. It also shows how often he has worked and eaten within the last hour.
- **Certificate list (14.4.5.8, p.40).** Lists every certificate he holds, with scroll arrows if they overflow.
- **Needs (14.4.5.9, pp.40-41).** For each need: a level bar, the bonus objects that affect it, and 10 spots for the characteristic. A "+" button spends a bonus point; available points are shown under "Religion".
- **Function bar (14.4.5.10, p.41).** Includes "jump to workplace".
- **Hover tooltip on a Viking (14.4.1.3, p.39).** Highlights his dwelling, spouse, workplace and children, and shows his name, current trade and training status once he has learnt a trade.

### Action menu (14.4.6-14.4.7, pp.41-42)
- Opened with a right-click on the character or on his mini-view. Only buttons available to that character appear.
- **Buttons:**
  - Go To
  - Assign Workplace (also school or barracks)
  - Take Away Workplace
  - Set Centre of Working Area
  - Indicate Working Area
  - Change Trade
  - Assign a Dwelling
  - Take Away the Dwelling
  - Look for Spouse
- **Change Trade (14.4.7.6, p.42).**
  - Lists only the trades he may take.
  - His current trade is in gold letters.
  - Trades he has mastered have a small crown.
  - Advanced trades sit one or two places below the trade they build on. Example: spearmaker under wooden toolmaker, which sits under woodcutter.
  - After choosing, you can assign the new workplace for most trades.
- **Contractor build list (14.4.9.1, p.43).** Uses the same kind of list as Change Trade.

### Keyboard (16.1, p.52), read from the rendered keycaps
- **When a character is selected:**
  - SPACEBAR: open character menu
  - O: jump to selected object
  - B: change profession
  - W: allocate dwelling
  - A: allocate workplace
  - G: go to
  - M: minimise character window
- **General:**
  - H: build house
  - S: build road
  - F1: online help
  - F2: main menu
  - F5: diplomacy
  - F7: character list
  - F8: technology chart
  - F9: quick save
  - F10: overview map
  - Tab: all tooltips
- **Misprints.** The keycaps for load game, save game and statistics are all printed as F4. The body text gives F3, F4 and F6.

### F7 character list (14.2.9, p.36)
- Alphabetical list showing what each person is doing, plus food and sleep status.
- Filters can be combined.
- **Type:** men, women, children, soldiers.
- **Trade selection list:** shows only men practising that trade; an "x" resets it.
- **Certificate selection list:** shows men holding that certificate, whether or not they currently work in it; an "x" resets it.
- **Defects:** single, unemployed (no trade or no workplace), homeless, hungry, childless (women), bonus points available.
- Clicking a person selects him and centres the view.

### F8 technology chart (14.2.10, p.37)
- Shows every trade and building obtainable in the current mission.
- Available ones are lit; ones not yet activated are dark and in brackets.
- It also shows which trades lead to an advanced trade.
- Left-clicking a trade or building opens a help window.

### F6 statistics (14.2.8.2, p.35)
- The Trades page lists the trades currently practised.
- The odd sentence about "Building" there is the manual's own.

### Building window (14.6, pp.45-48)
- **Hover tooltip (14.6.1, p.45).** Highlights everyone who lives or works in the building and shows its incoming ("<") and outgoing (">") stores.
- **People box (14.6.3.5, p.46).** Shows residents, workers and visitors. A left-click selects one; a right-click selects and opens his action menu.
- **Help button (14.6.3.6.2).** Online help for the building and its workers.
- **Workplace extras (14.6.5, pp.46-47).**
  - Incoming store, shown as e.g. "Wood 2/10".
  - Outgoing store.
  - Set Production Quantity: 0 to 9 or infinite.
- **School window (14.6.7.2, p.48).**
  - Up to 3 trainees on the left and the learnable trades on the right.
  - Selecting a trainee shows the trades he has already mastered in gold; he need not learn those again.
  - Clicking a trade starts a progress bar, and at 100% the trainee reports.
- **Messages (14.3, p.38).** There is a Work message filter. Workers report finished production quotas and students report finished courses.
- **Gold and crown, summarised.**
  - In Change Trade, gold marks the current trade and a crown marks mastered trades.
  - In the school list, gold marks mastered trades.
  - On the map, a master wears a hat.

## 3. Technology chart (pp.70-71, a two-page spread)

### Drawn connections
- **Column 1, no prerequisites:**
  - Trades: contractor, fisherman, scout, clay-worker, woodcutter, huntsman, farmer, carrier.
  - Buildings: barracks, school, dwelling tent, supply tent.
- **Clay-worker** leads to iron miner (printed "IRON MINOR"), potter, stonemason (printed "STONE") and house for two families.
- **Dwelling tent** leads to house for two families.
- **Iron miner** leads to iron smelter, which leads to toolsmith, armourer and weaponsmith.
- **Stonemason** leads to gold digger, which leads to goldsmith.
- **House for two families** leads to house for three families.
- **Woodcutter** leads to wooden toolmaker, which has two lines out:
  - a straight line to joiner;
  - a diagonal line to house for three families. It is clearly drawn, so the "unclear line" note at `claudedocs/VIKING_CULTURE.md:91` can be upgraded.
- **Spearmaker** leads to bowmaker, which leads to the defence tower.
- **Huntsman** leads to shepherd and shoemaker.
- **Farmer** leads to well, fruit collector, miller and mushroom collector.
- **Miller** leads to baker, which leads to brewer.
- **Mushroom collector** leads to druid.
- **Carrier** leads to merchant.
- **Supply tent** leads to warehouse. No line joins carrier and warehouse.

### Boxes placed with no incoming line
- **Spearmaker** is indented under wooden toolmaker. The text gives its parent as wooden toolmaker (pp.23, 42).
- **Weaver** sits in the next column on the same row as Shepherd; **Tanner** sits on the same row as Shoemaker. Neither shepherd nor shoemaker has an outgoing line. The row alignment is a hint, not something the manual states.
- The p.23 example lists only shepherd and shoemaker as open to a master huntsman. That is consistent with the tanner not coming straight after the huntsman.

### Conflicts and agreement with the data
- **Trade tree (`creatures.txt`, `AllowsJobType` on each master type).** It matches every drawn line, as listed below.
  - **Civilian (job 0)** lists trainee jobs 50 and 54-58, plus 60 and 73. Taken together these are exactly column 1's eight trades.
  - **Masters:**
    - hunter 12 → 63 shepherd, 65 shoemaker
    - clayworker 14 → 51 stonemason, 66 iron miner, 68 potter
    - farmer 15 → 52 fruit, 53 mushroom, 61 miller
    - woodworker 7 → 59, the wooden toolmaker (data name "joiner")
    - joiner 16 → 64 cabinetmaker (the manual's joiner), 77 weaponmaker (spearmaker)
    - weaponmaker 34 → 75 bowmaker
    - stonecollector 8 → 91 gold digger
    - goldminer 37 → 93 goldsmith
    - ironminer 21 → 74 smelter
    - ironsmelter 31 → 67 toolsmith, 76 armourer, 78 weaponsmith
    - miller 18 → 62 baker
    - baker 19 → 92 brewer
    - herb collector 10 → 90 druid
    - carrier_a_master 17 → 72 merchant
    - constructionworker 11 and fisher 13 open nothing.
- **Weaver and tanner come after shepherd and shoemaker [D].**
  - Data: shepherd master 20 opens 71 (weaver trainee), and `JobsAllowsHouse 20 "webmill_house"`. Shoemaker master 26 opens 70 (coatcutter trainee), and `JobsAllowsHouse 26 "coatcutter_house"`.
  - The house mapping is confirmed by `tools/cultures_footprints.py:74-75` (leather workshop → `coatcutter_house`, weaving mill → `webmill_house`) and by each house's `Inhabitant` list (coatcutter 70/25, webmill 71/27).
  - This contradicts the approximations at `VIKING_CULTURE.md:68` (tanner after huntsman) and `:69` (weaver); the row alignment in the chart agrees with the data.
- **Warehouse.**
  - Chart: drawn as following the supply tent.
  - Data: `JobsAllowsHouse 17 "stock_house"`, and job 17 is `carrier_a_master`'s `MasterJob` [D]. So the first master carrier unlocks it, which settles the guess at `VIKING_CULTURE.md:19`.
- **Houses for two and three families.** The chart draws a trade line into each; the data names a building instead:
  - `HouseNeedsHouses "home_house" "residence_tent" "potter_house"`
  - `HouseNeedsHouses "home_big_house" "home_house" "cabinetmaker_house"`
  - [G] This could mean the named house types are unlocked, or that one of each must actually stand. Undecided.
- **Other building unlocks match:**
  - well: farmer, `JobsAllowsHouse 15 "fountain_tent"`
  - defence tower: bowmaker, `32 "tower_house"`
  - temple: mushroom collector, `10`
  - the rest are listed in `tribes.txt`
  - StartHouses: fisher, hunter, clayworker, residence, woodworker, farmer and stock tents, plus school and barracks. These are column 1's buildings and the workplaces of the base trades.
- **Data houses the manual never mentions.** `merchant_house` and `tailor_house` are in AllowedHouses with no unlock.
- **No master types for merchant or scout [D].** All 99 types were checked: only `merchant_trainee` (72) and `scout_trainee` (73) exist.
- **Name aliases [D/G].**

| Data name | Manual trade |
|---|---|
| woodworker | woodcutter |
| constructionworker | contractor |
| stonecollector | stonemason |
| berrycollector | fruit collector |
| herb collector | mushroom collector |
| joiner | wooden toolmaker |
| cabinetmaker | joiner |
| weaponmaker | spearmaker |
| weaponsmith | swordmaker |
| armorsmith | armourer |
| coatcutter | tanner |

  The data's "joiner" (wooden toolmaker) and the manual's "joiner" (furniture) collide.
- **Needs per job level [G, strongly supported by the pattern].**
  - `jobdescription.cif` has 10 entries, Job 0 to 9. They appear to match the creatures' `JobLevel` field:
    - base trainee 0, base master 1
    - second tier 2/3, third tier 4/5
    - carrier 6, merchant 7, scout 8, soldiers 9
  - `Motivate` is "0 0" for levels 0, 1 and 6-9, "0 20" for levels 2/3, and "20 20" for levels 4/5. This matches the manual's food+sleep, +conversation and +religion rows exactly, with one exception.
  - **Iron smelter conflict:** its level is 4/5, which implies religion, but the manual (p.57) lists no religion for it.
  - `JobEducationValue` by level is 20, 5, 15, 5, 10, 5, 1, 1, 5, 10. [G] Possibly experience-related; I could not verify this.
- **Mission creature ids: an open conflict between the docs.**
  - `CULTURES_MISSION_FORMAT.md` maps a `SetCreature` id to a section ordinal (55 → soldier_c) and uses id−100 for animals.
  - `CULTURES_TUTORIAL_1.md` maps the id to `MasterJob` (55 → constructionworker_trainee).
  - `MasterJob` reproduces the tutorial's named wildlife exactly (180 rabbit, 181 brownbear, 190 fish 05, 191 butterfly2, 192 butterfly4, 194 boar, 195 moskitoes). By my count, ordinal 80 is `baby_female`.
  - This decides every starting settler's trade and whether he starts as trainee or master.
- **Settler trade options [G].**
  - `constructionworker_trainee` has an empty `AllowsJobType`, yet Sven, who starts as one, becomes the hunter.
  - So the base list likely applies to everyone: options = civilian's list, plus the `AllowsJobType` of every master type whose certificate he holds.
  - `JobLevel` may be the sort key behind the "one or two places below" ordering in Change Trade.

## 4. How fast experience accrues and what counts as working
- **No rates or thresholds anywhere in the manual.** The school takes "a short time" (p.23) or "some time" (p.28).
- **Two phrasings of what earns experience:**
  - "as time passes" while practising the trade (11.7.2, p.20);
  - the whole time he is working (11.10.3.1, p.22).
- **What counts as work:**
  - A worker with no assigned workplace does no work (p.22).
  - Every need interrupts work (11.6, p.19).
  - Workers without a workplace building just idle (p.22).
  - Taken together, experience most plausibly accrues only while actually working [G]. The manual never states it outright.
- **Productivity.** Masters and tools raise output (pp.21-22, 24). The character window shows work frequency over the last hour (p.40).

## 5. Contradictions inside the manual, listed and not resolved
- **Production quantity:** 1 to 9 on p.24, but 0 to 9 or infinite on p.47.
- **Barracks carriers:** up to 5 on p.31 (and the data's 5), but max. 3 on p.60.
- **Workers per building:** the fruit farm and shepherd's hut prose says "one or more", but the WORKERS row says 1. 11.11.2 says 1 to 3 per workplace in general.
- **Bonus points:** p.20 says finishing a training course gives a bonus point, but pp.23, 28 and 48 say school-made masters get none.
- **Build house key:** the heading on p.33 says B, but the TOC and p.52 say H, and B is change profession.
- **F-key misprints** on p.52 (load, save, statistics).
- **Soldier groups:** CTRL with 0-9 on p.45, but 1-6 on p.52.
- **Appendix order:** 16.3.16 comes before 16.3.15.
- **Leftover German:** some table labels, and the supply tent's description, are still in German.
