# Job system

The engine recreates Cultures' trades: who may take which trade, how experience
earns a master certificate and bonus points, how the first master of a trade
opens the next trades and buildings for the whole tribe, school, workplaces,
needs by trade, and the job setup each mission script declares. Everything is
read from the player's installed game at runtime; nothing from the game is
copied into the repository.

Evidence tags used below and in the code comments:

- **[D]** read from the installed data,
- **[M]** stated by the manual (`Manual.pdf`, page numbers as printed in the footers),
- **[A]** our own approximation, where neither source says enough.

| File | Role |
| --- | --- |
| `src/cultures/jobs.odin` | Reads the job book from the four tables below and cross-references it. |
| `src/cultures/job_rules.odin` | The rules, each tagged with its evidence. |
| `src/cultures/job_session.odin` | One mission's job state, seeded from its script. |
| `src/cultures/mission_text.odin` | Mission text files, for the names scripts give settlers. |
| `src/cultures/viewer_jobs.odin` | Keys, the chart, notices and the settler's look in the game session. |
| `src/cultures/viewer_settler_gui.odin` | The original's settler window, Change Trade list, command ring and target picking. |
| `src/cultures/viewer_ingame_gui.odin` | Drawing with the original's in-game GUI art: sprites, buttons, fonts, bars. |

## Data read

| Table | Fields |
| --- | --- |
| `data_v/ve_graphics/creatures/z_creature_descriptions.cif` | Per `CreatureType`: `MasterJob` (the job number, unique), `JobLevel`, `EducatesJobType`, `AllowsJobType`, `ForbidsJobType`, `MasterType` flags, `NameText`. |
| `data_v/vg_logic/jobs/jobdescription.cif` | Per job level (`Job`): `Motivate` (two weights), `Energy`, `Condition`, `JobEducationValue`. |
| `data_v/vg_logic/tribes/tribes.cif` | Per tribe: `AllowedHouses`, `StartHouses`, `AllowedJobs` ranges, `JobsAllowsHouse <master job> "<house>"`, `HouseNeedsHouses "<house>" "<needed>"...`. |
| `data_v/ve_graphics/houses/houses.cif` | Per house: `Inhabitant` jobs, `NumberOfWorkers`, `NameText`, and whether a `Stock 0 ...` row gives it an incoming store (`Stock 1` is an outgoing one). |
| `data_v/gg_text/ongame_creatures_eng.sal`, `ongame_houses_eng.sal` | Trade and house names, by `NameText` row. A leading `[ ` marks a trade's master form. |

Each creature type is one job, and a mission's `SetCreature` id is that job
number [D: every one of the 19,806 installed placements names a `MasterJob`].

## Rules

**Who takes a trade.** Grown men who are not soldiers [M 11.9: women take no
trade; D: read from `MasterType`, where 2 = human, 4 = male, 16 = child,
32 = baby, 128 = soldier, judged by which types carry each value].

**Which trades a man may take** is personal [M 11.10.3.1.3]. Every man may take
the civilian's `AllowsJobType` trades: woodcutter, contractor, huntsman,
fisherman, farmer, clay-worker, carrier and scout [D; M 11.10.3: the simple
trades open to anyone]. Each master certificate he holds adds the trades its
type allows, for example a master clay-worker may take stonemason, iron miner
or potter [D; M p.23: a master huntsman may become a shepherd or shoemaker, not
a wooden toolmaker]. The tribe's `AllowedJobs` ranges and the mission's
`ForbidJob` commands narrow the list.

**Certificates.** A trainee job leads to a certificate when it educates a job
whose type forbids the trainee job back [D: `EducatesJobType` and
`ForbidsJobType`]. That pairing picks out the 30 civil trades. The soldier
ranks educate the next rank without the back-reference, and merchant and scout
have no master form. A man holding a certificate keeps it for life and is
offered that trade in its master form, never its trainee job again [D, M 14.4.7.6].

**Experience.** A man gains experience only while he works at a workplace whose
`Inhabitant` list includes his job, or as a workshop's carrier (see Workplaces)
[M 11.10.3.1, 11.10.2: a worker without a workplace does no work; D]. Every
finished piece of work (a workshop cycle, a good a gatherer brings home; a
carrier's delivery [A]) adds his job level's `JobEducationValue` (0x45b6f8,
called from 0x457002 and 0x4571af; see docs/PRODUCTION.md) [D: the value is 20,
15 and 10 for the three trainee tiers and 5 for masters]. At
`EXPERIENCE_PER_CERTIFICATE` (100, 0x45b6f8) [V]:

- a trainee receives the certificate, becomes the master job, and earns one
  bonus point [M 11.10.3.1.2];
- a master, or a trade without a master form, earns another bonus point
  [M 11.7.2: bonus points come from working long enough at a trade].

A woodcutter trainee therefore needs 5 deliveries (3 with tools in the
original; tools are not modelled); a trainee at value 10 needs 10 pieces.
Soldiers and civilians learn nothing by working.

**Changing trade** before the certificate loses the experience; certificates and
bonus points stay [M 11.10.3.1 note]. The workplace is taken away, and the new
one can be assigned straight after [M 14.4.7.6].

**Bonus points** raise strength, stamina, rhetoric or piety, at most 10 each
[M 11.7.2]. Their effect on needs is not modelled, because needs are not
simulated.

**School** teaches any trade the tribe already has a master of, without the
usual prerequisite, takes up to `NumberOfWorkers` students (3) [D, M 11.11.4],
and gives no bonus point [M 11.10.3.2]. Study takes `STUDY_SECONDS` (120 s)
[A: the manual says "a short time"]. A graduate leaves school, which frees his
seat for the next student [A]. Choosing the course a student is already taking
keeps his progress.

**The tribe's trades and buildings.** The first master of a job counts for the
whole tribe [M 11.10.3.1.3, 14.2.10]:

- a trade is open to the tribe from the start, or once the tribe has a master
  whose type allows it; the technology chart lights these;
- a house is available when the tribe allows it and it is a start house, or a
  master job has opened it (`JobsAllowsHouse`), or every house it needs is
  available (`HouseNeedsHouses`) [D, M 11.10.3.1.4].

`HouseNeedsHouses` names only the family houses. We read it as "the needed
house types are available". That matches the technology chart, whose lines into
the two family houses come from the clay-worker (who opens the potter's
workshop) and the wooden toolmaker (who opens the furniture workshop)
[M pp.70-71]. The other reading, that the needed houses must stand, is not
modelled; it lives in one predicate (`house_available`). Mission scripts may
forbid a house (this wins over every unlock) or allow one outright.

**The other tribes take the Viking tree (engine design, not the original).** In
`tribes.cif` only the Vikings have a tree; the Maya, Inuit and Native Americans
start with every house they have [D, `docs/research/survey/tribe_tech_trees.md`].
The later games give every civilization one shared tree, keyed by building type
and drawn with its own art [D, `docs/research/survey/later_games_tribes.md`].
In play this engine does the same (`src/cultures/tribe_houses.odin`):

- every Viking house gets, for tribes 2, 3 and 4, a variant house type named
  `tribe<id>:<viking house>`, appended after the houses.cif types so their
  indices stay put. It runs the Viking house's logic (inhabitants, workers,
  state, stores with pile flags cleared, production, level, construction goods,
  name text) and is drawn with one of the tribe's own buildings (landscape
  element, door, sign offset, fire overlays, ruin);
- the donor is chosen by role (hunting, fishing, fields, wood, mining, crafts,
  metal, stores, homes by size, school, temple, barracks, tower). The tribes have
  6 to 14 buildings, so one donor draws several variants (the Inuit igloo stands
  for ten);
- the Viking tower holds archers (jobs 79-81), which the Inuit and Native
  American `AllowedJobs` leave out, so for them the tower is their own defended
  building (`eskimoes_barracks`, `indians_tower` with its job 40) instead;
- the tribe's description takes the Viking `AllowedHouses`, `StartHouses`,
  `JobsAllowsHouse` and `HouseNeedsHouses` lines with each name mapped. Its jobs,
  colours and overlays stay its own. Their original houses leave the build
  lists;
- a mission that starts a tribe with its own buildings is treated like one that
  starts the Vikings with advanced buildings: a placed tribal building joins the
  tree as the variant it draws when that Viking house's trades include all of
  its own, or both are dwellings without trades (`placed_house_type`). On the
  installed data that switches 22 types (homes, woodcutter, hunter, fisher,
  farmer, berry collector, gold mine, goldsmith, store, Maya tower). By its role
  the Maya warrior's house (`maya_barrack`) joins as the barracks too, though its
  data lists archers: the Mayans have their defence tower besides, and the
  warrior's house is their equivalent of the Viking barracks [O: the user]
  (`TRIBE_ROLE_SWITCHES`). Like it, it holds no archers and cannot be defended
  (no State 128), by the user's choice, and keeps its name: the Mayans' barracks
  variant shows "Warrior's house" (`TRIBE_VARIANT_DONOR_NAMES`). The Inuit have nothing else to serve as a
  tower, so the ice fortress (`eskimoes_barracks`) stays their tower with its own
  logic; their barracks is the variant drawn as an ice fortress and named "Ice
  barracks" (`TRIBE_VARIANT_NAMES`; the game's texts have no name for it) [O: the
  user]. The Maya temple and little home C, the Inuit temple, and the Native
  Americans' second woodcutter's building (`indians_worker`), war tent, tower and
  temple keep their own logic. The data names `indians_worker` "Woodcutter's
  tent", as the woodcutter's tent variant is named, so it is shown as the
  "Woodcutter's lodge" (`TRIBE_VARIANT_NAMES`) [O: the user saw two pictures
  named "Woodcutter's tent"];
- rules keyed on a house name (the school, the rabbit tent, the economy
  config's per-type store totals) compare a variant's Viking source
  (`house_logic_name`).
- every variant whose donor is not the building it stands for is drawn with a
  picture of our own (`src/cultures/house_art.odin`, the user's request:
  `house_art_painted`). Only the variant a placed tribal building joins the tree
  as (the Inuit hunter's igloo as their hunter's tent) and the temple keep the
  donor's sprite, so no two buildings of a tribe look alike [O: the user saw
  buildings sharing one]: 26 Maya, 33 Inuit and 30 Native American pictures. A
  workplace is the tribe's building for its role (an igloo, a stone igloo with a
  chimney for metal; a sandstone hut with a thatched roof; a tipi, or a reed
  lodge for crafts, metal and stores) with the props of its own trade in the yard,
  drawn 1.6 times life size to read at the game's scale (logs and a chopping
  block, planks and a sawhorse, bows and a target, a sheep pen, a mine mouth and
  cart, a kiln, an oven, barrels, a loom, an anvil, a furnace, a shield rack, a
  market stall ...). Homes are the tribe's dwelling by size; the well, the school
  and the Ice barracks (three joined ice domes between two towers) are whole
  designs. No game art is used: each is a small
  scene of shapes (domes, cones, boxes, poles, panels) on the donor's base area,
  with the door at its entry, painted when the type is first drawn. The painter
  shades with one light from the left, casts the shadow to the right, outlines
  the shapes and steps the colours with a dither, so the pictures sit among the
  game's. The donor's door, sign, fire overlays and ruin stay. Building sites show
  the picture faint, and clicks pick its solid pixels.

The build menu (`construction_menu`) and the computer players' view
(`player_view_build`) list a tribe's houses by the Viking house each stands for,
so the menu keeps the Viking order and the computer players' Viking-named plans apply to
every tribe; the house built is the tribe's own. In 20-minute autoplays of the earlier brain v3 (removed) on
c1_11, c1_03 and f_009 the Maya, Native American and Inuit players build from
the tree (for example the Native Americans a joiner and a farm). For the Inuit
and Native Americans the weapon workshops and barracks are reachable, and the
barracks rows name the Viking soldier jobs (79-87) their `AllowedJobs` exclude.
A recruit of theirs becomes the warrior the original creates for his tribe
instead (`tribe_creation_job`: the Inuit spearman 43, the Native American
archer, soldier or spearman 40/41/42), so his tribe's heads fit his body. The
original's barracks writes the table's job as it stands [V, 0x415e88/0x415fc3,
`docs/research/combat/ranged.md`], but only the Vikings have one there. Those
warriors have one rank: rows II and III are not offered to them, and Release
gives back no kit, as the original's discharge returns kit for 79-87 only.

The tribes' head art covers only the jobs the original gives them. The Inuit
head is a whole fur parka, and it and the Native American and Maya heads lack
frames for most Viking work and carry animations. Where a person's head has no
frame, the engine borrows his plain walk's frame (carry walks) or draws a
substitute head, so no one draws headless
(`docs/research/rendering/head_fallback.md`, `head_source`).

On the installed data each of tribes 2, 3 and 4 opens 37 of its 39 houses once
every certificate is held, the same as the Vikings (tailor and merchant have no
unlock line). Probes and the semantic checks read the data as installed and see
no variants.

**Workplaces** take `NumberOfWorkers` people, or one when the field is absent
[D; M 16.3: every workshop without a count takes one worker]. Where the manual
and the data differ, the data is used: the weaving mill takes 3 [D] where the
manual says 1. A workshop with an incoming store also takes one carrier, who
fetches its raw materials and takes its goods away [M 11.10.5.3, 11.11.2,
appendix 16.3; D `Stock 0`]. The jobs at job level 6 are the carriers (60 and
its master form 17) [D]. This picks out 18 houses: the 17 the manual's
building list gives "max. 1" carrier (the workshops, the bakery, the mill, the
brewery and the temple) and the Maya goldsmith [M 16.3, D]. Gatherers' tents,
mines and the fruit, mushroom and shepherd huts have none; stores and the
barracks list carriers as their own inhabitants.

A player may send a settler only to one of his own houses that employs the
settler's job (or takes him as its carrier) and has room. Scripted assignments
are kept as written, because scripts send pupils to school and a woman to a
fisher's tent. A scripted settler whose job the house does not employ is there
as a visitor: he takes no place and earns no experience.

**Needs** follow the job level: food and sleep always, conversation when the
level's second `Motivate` weight is set, religion when the first is [D; M
appendix requirement rows]. The manual lists no religion for the iron smelter,
whose level carries it [D]; the data is used.

**Looks.** A settler whose job changes is drawn as the new job's creature type,
with its own walk style and remap [D]. The woodcutter's trainee and master
types share both. A new type also recomputes the job hat (0x45c09d): a master
type (MasterType 64) wears his tribe's master hat (overlay category 8), so a
certificate puts the manual's master hat on him. Head and hair stay as rolled
(`src/cultures/person_overlays.odin`).

## Mission setup

`job_session.odin` reads a mission script's `StartUp` section:

| Command | Effect |
| --- | --- |
| `SetCreature <player> <job> <x> <y>` | A settler in that job. A settler placed as a master holds the certificate, and his tribe counts the job as mastered. A Viking warrior (jobs 79-87) placed for an Inuit or Native American player becomes that tribe's warrior (43, or 40/41/42 for archer/soldier/spearman), as every creation in the original does (`tribe_warriors.odin`; [V] 0x411057, [O] c1_02, see `docs/research/rendering/spec_heads.md` section 3). |
| `Tribe <player> <id>` / `TRIBE` | The player's tribe. No script assigns player 0 a tribe; unassigned players use tribe 0, the Vikings [A]. |
| `ForbidJob`, `ForbidHouse`, `AllowHouse` `<player> ...` | Narrow or widen the player's trades and houses. House names are matched without case. |
| `SetCreatureWork <cx> <cy> <hx> <hy>` | Sends the settler on one cell to the house on another. When two people share the cell, the one whose job the house employs is meant; in every installed case exactly one does. Otherwise the cell is ambiguous and left unassigned. |
| `SetCreatureName <x> <y> <id>` | Names the settler by a row of the mission's text file (`sn <id>` sets a row, each `s` takes the next). It replaces the name drawn at creation (below). |

### Settler names

Evidence: [research/interface/settler_names.md](research/interface/settler_names.md). Code:
`src/cultures/human_names.odin`.

- Every human has a name from the moment his record exists, scripted settlers
  and births alike (`job_session_name_new_human`, called from `begin_job_session`
  and `job_session_add_baby`). One number is drawn right after the six
  characteristic points and picks `list[n % count]` from the lists of the
  owner's tribe (the mission's `Tribe` lines, read before any settler is placed)
  and sex (MasterType male or female bit) in `humannames.cif` (read from
  `data_v` at the first mission; ten `[NameGroup]` sections of `Mode <tribe>
  <sex>` and `Name "..."` lines, repeats counted, no duplicate check). The name is
  stored in the settler, cut to 35 bytes.
- Placeholders: `#<NO NAME>` for an owner outside players 0..5, a missing
  list or no name file; `(?)` for a human type with neither sex bit. Neither
  draws a number when there is nothing to pick.
- **The draw uses the settler's own roll, not the sim's stream** [I]. The
  characteristic roll of this engine is a hash of the settler's source number
  (`needs_roll_characteristics`), not a draw from the shared RNG, so the name
  draw continues that same stream and nothing else's random numbers shift. The
  frozen autoplay hashes in [AI.md](AI.md) are unchanged. The original names are
  therefore not reproduced one for one (its RNG state at creation is unknown).
- `SetCreatureName` replaces the drawn name (`job_settler_name`: the mission text
  first, cut to 35 bytes, then the drawn one); growing up keeps it. Every place
  that shows a name already goes through `job_settler_name` (settler window,
  house window lists and signs, notices).
- Not done: the Rename button's edit box and saving names.

Player 0 is the human player [A: every `ForbidJob` and `ForbidHouse` in the
installed scripts names player 0]; the windows give player 0's orders only to
player 0's settlers, the job keys and right-click walk orders alike. Every
order goes through the player command layer (`player_commands.odin`,
[AI.md](AI.md)), which takes the ordering player as a parameter, so computer
players order their own settlers by the same checks. A selected creature that
is not a settler of the session can still be walked.

## Controls in the game session

A selected settler gets the original's settler window, drawn from the game's
own GUI art at the screen's bottom-right corner, 1:1 up to a 1080-row window
(`viewer_settler_gui.odin`; layout in `CULTURES_UI_FORMAT.md`, In-game
windows). The window has two forms.

- **A man's** shows:
  - a live view of him, his name, and his trade (a master's with the crown).
    A right-click on the live view (a woman's or child's too) opens his
    command ring at the pointer when he is one of the player's own, as a
    right-click on him on the map does (the user's rule; the original's
    right-click there is not traced [U]);
  - the education bar: a trainee's way to his certificate, a student's course,
    or solid for a master;
  - the status icons (only the workplace is known to the session, so the
    others stay dark), and "has nothing to do at the moment" when he has no
    workplace;
  - his diplomas;
  - the needs rows, with the points spent on strength, stamina, rhetoric and
    piety and a `+` button each;
  - the bonus points still to spend.
- **A woman's or child's** shows the type line, the status icons and the food
  and sleep bars.

Needs are not simulated, so every needs bar is full. The function bar centres
the view on him, on his workplace, or keeps following him (the observe button,
until another settler is selected). Rename's place in the bar stays empty.

| Input | Action |
| --- | --- |
| Right-click on one of player 0's settlers | Selects him and opens his command ring around the mouse: Go to (not for children), Assign workplace (a man who is not a scout or merchant) and Detach workplace when he has one, Change profession (a grown man who is not a soldier). Any command closes the ring, as do Esc and a left-click elsewhere. The original also offers homes, spouses, building and work-range commands, which the session does not model. |
| Right-click elsewhere | Sends the selection walking and closes the ring; a selected child, who takes no Go to, is deselected instead. While a command waits for its target, the right-press gives it up and the click then acts as usual. A right-drag pans the map only when it starts over the map. |
| Go to | Waits for a left-click on the map and walks there ("Send to" under the pointer). |
| Assign workplace, E | Waits for a left-click on one of his player's houses ("Choose a workplace"). A house that employs his job, or takes him as its carrier, and has room takes him; a school opens its course list; any other click leaves the command waiting with a notice. A right-press gives it up. The manual's key is A, which pans the camera in this viewer. |
| Change profession, B | Change Trade at the mouse [M 16.1]: civilian, mastered trades in master form and learnable trades, in the original's order and indents. His current trade is always listed, in gold; choosing it changes nothing and keeps his workplace. After a real change a man goes straight on to choosing a workplace, unless his new trade is constructor, civilian, scout, merchant or a soldier rank. The list's close box or B closes it, its move button drags it, and a long list scrolls with its arrows or the wheel. |
| 1-4, `+` | Spend a bonus point on strength, stamina, rhetoric or piety. |
| F8 | Technology chart for player 0's tribe [M 14.2.10]. It lists the trades and houses the mission can still give (its forbids and the tribe's ranges allowing); those open now are lit, the rest dark in brackets. While it is open, the other job keys do nothing and a right-click sends nobody walking. |
| Esc | Closes, in turn, the chart, the trade list, a waiting command or the ring [A]; with none open, leaves the mission for the menu it was started from. |

Clicks, the wheel and right-clicks over a window stay there and do not select,
zoom or send anyone walking. Every window closes with the selection.

Certificates and bonus points earned by player 0's settlers show as a notice:
the settler and trade for one, a count when several come in the same frame.
Other players' settlers learn the same way, unannounced. The notices and the
technology chart are our own presentation.

## Verification

`--check` reproduces the data survey:

```
Jobs: 99 job types, 10 job levels, 5 tribes, 55 workplaces; 276 job references (0 unresolved), 222 house references (0 unresolved), 0 unresolved job levels
Job rules: 30 trades with a certificate, 8 open from the start, 32 opened by a job (32 by exactly one, 3 employed by no house); tribe 0 opens 37 of 39 allowed houses once every certificate is held; 82 people's jobs (0 without a look)
Mission jobs: 45 scripts, 2888 settlers (316 placed as masters), 361 scripted workplaces (347 fit the job, 5 cells unmatched, 0 ambiguous), 84 forbidden jobs, 102 forbidden houses, 8 allowed houses, 47 tribe commands, 0 ignored commands
```

It also names what does not resolve: the trades no house employs, the two
allowed houses no rule opens, and the script with unmatched work cells
(`m_003`, whose five target cells hold no house). Of the 347 fitting assignments, one is
a carrier at a workshop (f_007's temple) and five come from shared cells. The
mission numbers were recounted by an independent script over the same files
and agree.

`--smoke-test game` plays the windows with synthetic key presses and clicks,
through the same pointer path as the live loop:

- In Tutorial 1:
  - B opens Change Trade at the mouse. A click on the huntsman's row makes Sven
    (a contractor, as the briefing says) a huntsman and starts workplace
    picking, which Esc gives up.
  - He is redrawn with the huntsman's spear (the check compares his animation
    before and after). The mission places no huntsman's tent, so no workplace
    takes him.
  - Choosing huntsman again changes nothing, not even the notice.
  - With the chart open, B does nothing, and Esc closes the chart before it
    would leave the mission.
  - Every trade of the data's tree has its row in the original's order table.
  - A right-click on Sven selects him and opens a ring of Go to, Assign
    workplace and Change profession.
  - Change profession opens the list and its close box closes it.
  - Go to and a click on the ground send him walking, and Esc closes the ring.
  - A click on his window keeps the selection; one on open ground clears it.
- In f_010:
  - The woodcutter trainee the script sets to work earns his certificate after
    500 s, and his tribe gains a woodcutter master.
  - His ring's Detach workplace frees him, and E and a click on his tent give
    it back.
  - Choosing his current trade then keeps the tent and starts no workplace
    picking.

It writes `test-tmp/game-jobs*.png`:
- Tutorial 1's chart, where the mission's forbids leave three trades and two
  houses;
- `game-jobs-1080.png`, the windows and the ring 1:1 at 1920x1080 for a pixel
  comparison with the original's screenshots;
- `game-jobs-picking.png`, a waiting command's hint. Synthetic tests in `jobs_test.odin`,
`job_rules_test.odin`, `job_session_test.odin` and `mission_text_test.odin`
cover the reader, every rule and the session.

## Limits

- **No construction.** The contractor (55), merchant (72) and scout (73) work
  in no house's `Inhabitant` list, so here they can take their trade but never
  practise it. Tutorial 1's goals (build a huntsman's tent, then make Sven a
  master huntsman) need building, which this engine does not do.
- **Experience comes from the economy** (docs/PRODUCTION.md): a settler whose
  work the economy does not model (huntsman, fisherman, shepherd) earns none.
- **Timings are ours** [A]: `STUDY_SECONDS`.
- **Carriers learn per delivery** [A]: the code read credits only cycles and
  gatherers' deliveries.
- **`ForbidJob 0 17`** (Tutorial 1) names the carrier's master job. It is
  stored, and has no effect: the carrier trainee job (60) is forbidden too.
- **The house availability rules have one consumer, the F8 chart**, because
  there is no build menu.
- **Not modelled:** soldier promotion (barracks and gold), production
  quantities, the working-area centre, the effect of characteristics on needs,
  and the master hat.
