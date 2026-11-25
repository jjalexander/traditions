# Cultures (2000) game rules gathered from survival-test

survival-test (`H:\Rust Projects\survival-test`, mostly the `cultures-mechanics` branch:
`claudedocs/VIKING_CULTURE.md`, `claudedocs/CULTURES_MECHANICS.md`, `data/culture/vikings.toml`,
`crates/survival_sim`, and its commit messages) recorded these rules of the original game
while building its own. They are brought here so traditions holds them; none is implemented in
traditions yet unless another document says so.

**Tags.** **[M p.N]** is the manual by printed page number, as survival-test cited it (traditions'
own documents cite manual sections, `[M 16.3]`). **[D]** is the installed game's data files.
Quantities survival-test chose itself (ticks, rates, radii, factors) are left out; where a rule
was only stated as "as in Cultures" without a page, it says so. Nothing here was re-read from the
manual for this document.

## Stores and the main warehouse

- The supply tent holds 100 of each good; the warehouse 200 of each and is defended; the main
  warehouse holds as a warehouse does and is a prayer site, through its Sacred Fire [M p.27].
  survival-test elsewhere quotes "800 and at most 100 of each good" for the warehouse and main
  warehouse [M p.58]; the two pages need reconciling against the manual.
- The main warehouse comes in three forms: the clan's ship on the shore
  (`headquarter_ship_house`), a wooden tower (`headquarter_house`) and a large wooden hall or tent
  (`headquarter_tent_house`) [M p.27, 58; D houses.cif]. None is among the tribe's
  `AllowedHouses`, so it is never built: each mission has exactly one from the start [D]. The
  forms differ in footprint, door and look (`CULTURES_HOUSE_FORMAT.md`).
- The supply tent is a start house. The warehouse is opened by the tribe's
  `JobsAllowsHouse 17 "stock_house"`, so the first master carrier opens it [D]. (An older
  survival-test commit said a master clay-worker; the data line contradicts it.)
- Stores and the barracks are staffed only by carriers [M p.58-60].
- Each store keeps its own share of the goods. For each store the player sets how much of each
  good it should keep and a minimum that merchants leave behind. Goods a settler deposits go
  into the share of the store at whose door he stands [M p.27]. (traditions departs from the
  original's room per good: see `PRODUCTION.md`, Storage.)

## Carriers and merchants

- Each carrier serves the one building the player assigns. A workplace carrier brings its
  inputs and takes its products to the store, so the workers only make [M p.24].
- A warehouse carrier collects what the workplaces nearest his store made and brings it there,
  working outward from the store's working-area centre [M p.24-25].
- A carrier assigned to a barracks brings from the store one kit for each kind of soldier
  [M p.24, 31].
- A merchant is assigned to a store and brings it, from other stores, what it should keep. His
  handcart holds up to 10 units, of mixed goods [V 0x45c910 loop, correcting "of one good" read
  from M p.25, 27-28; `research/production/merchants_and_stores.md` §9]. Merchants also trade with tribes,
  only friendly ones: he takes the agreed goods to the tribe's store and brings back what was
  offered [M p.44].
- survival-test notes the manual's appendix allows more than one carrier at some buildings.

## Homes, women and food

- A dwelling tent houses one family; the houses for two and three families house two and three,
  each family in a place of its own. A family place holds a man, his wife and one child
  [M p.26]. Homeless women ask to move into a free home [M p.26].
- Women take no trade but keep house. A grown woman living in a home, married or single, keeps
  house for everyone living there, of whatever family. Each family's place has its own pantry
  [M p.18-19, 21, 26].
- She fetches food into the pantry from a store, a food producer's workplace or a pile, and
  gathers berries [M p.21]. Women also bring furniture and crockery home [M p.18, 21, 26].
- The hungry eat first from the home pantry; otherwise at the nearest food pile, store door
  (main warehouse, supply tent or warehouse), or workplace of a food producer holding food, such
  as the huntsman's tent or the bakery [M p.19]. (survival-test also counted the fisherman's and
  fruit collector's huts.)
- Berry bushes grow wild on grassland, each holding a few berries that grow back. The hungry eat
  them where they grow [M p.18, 19, 21].
- All food is one good [M].
- A birth needs at least 4 pantry units in the home [V 0x457c0a]; the manual says 5
  [M p.43 §14.4.8.1].
- What work costs in food and rest is the same for every trade (Energy 20, Condition 20 at every
  job level); the levels differ only in whether they need conversation and religion
  [D jobdescription.cif].

## Needs, characteristics, life and death

- Sleep adds a fixed amount rather than restoring to a level: a nap in the open +10% (1000 of
  10000), a visit home +50%, and +50% more with furniture. A settler sleeps when rest is below 25%
  and naps again while it stays below, so the manual's "30% in the open, 50% at home, full with
  furniture" is roughly what one sees [M p.19, 21; V 0x457a8f, 0x457f13; docs/NEEDS.md]. The
  homeless, soldiers and scouts sleep where they stand.
- Settlers talk with someone beside them or with family at home. Religion is a need of men only,
  and only of job levels 4 and 5 (the smiths, bowmaker, brewer, goldsmith); levels 2 and 3 need
  conversation only [D jobdescription.cif Motivate]. Below 20 such a man does not start work;
  between 20 and 60 he works on, and goes to pray or talk only when an errand failed or he has
  no work [V 0x45b845, 0x45b941, 0x45a52e]. A talk lasts about 41 s and gives +20 at each of its
  7 (woman) or 10 (man) speaking moments [V 0x45b441; D].
  Prayer sites are the main warehouse's Sacred Fire, the temple (and graveyard), and his own home
  while its Sacred Fire burns [M p.18-21, 27, 28; V 0x457f42].
- Each characteristic lowers one need's cost per work cycle: strength food, stamina rest,
  rhetoric conversation, piety religion, one point off a cost of 20 each. Each runs 0-10, so at
  10 the work cost halves; walking and the passive decay are not affected [V 0x45b872]. (The
  manual's "barely exists" [M p.20] overstates it.)
- Every settler has a life force (0-200). Food at zero (at most 0.5%) drains it, as do wounds;
  sleep, conversation or religion at zero do not. It comes back slowly while he is fed (full in
  about 25 minutes, regardless of rest); a settler dies when it is gone (about 10 minutes of
  starving from full), and the game is lost with the last settler [M p.21; V 0x45a3f4, 0x45a2ad].
- Nobody dies of old age or of natural causes [M p.18]. survival-test read the manual's naming
  only babies, children and grown men and women as meaning there are no elders and men work for
  life, and tagged that reading its own.

## Bonus objects

- Bonus objects are tools, shoes, furniture, crockery and oil; all but homes wear out with use
  [M p.20-21].
- Furniture doubles what sleep at home adds (+50% more) [M p.21; V 0x457f3d]. Crockery doubles
  the home's food: one food carried home becomes 2 pantry units, 4 with crockery; one home meal
  eats a unit and gives +50% food, where a meal at a store gives +20% [V 0x457d48, 0x45796e,
  0x457b6a]. An item lasts 39.8 minutes [V 0x4198fe].
- The house's woman, not the druid, brings oil home and lights the Sacred Fire; the druid makes
  the oil at the temple from mushrooms. While the fire burns (39.8 minutes per oil), every man
  living there regains full religion on each visit home [V 0x458b8d, 0x41a551, 0x457f42; D
  temple Stock rows]. The manual credits the druid [M p.20-21, 26, 28]; no code for a druid
  delivery was found.
- Grown settlers wear shoes, which reduce how much walking tires and hungers them; workers carry
  the best tool, wooden or iron, which speeds work [M p.20-21].

## Work

- A master works faster than one still learning [M p.24] (how much is not given).
- The manual's appendix gives up to three workers to the gathering huts: farm, fisherman's,
  huntsman's, woodcutter's and clay-worker's tents, stonemason's tent, iron and gold mines;
  workshops take one [M p.72-80].
- A workplace can be given a working-area centre, from which its gatherers look outward
  [M p.24]. survival-test also had it make 1 to 9 batches or without end, "as in Cultures",
  uncited.
- Students leave school to eat as soon as they are hungry and come back afterwards; time spent
  learning is kept [M p.64].

## Goods, trades and buildings

Viking goods: wood, stone, clay, iron ore, gold nuggets, grain, food, leather, wool, mushrooms,
water, flour, beer, iron, gold, wooden tools, iron tools, furniture, crockery, shoes, leather
armour, tunics, spears, bows, swords, iron armour and oil [M p.19, 30, 55-67].

Gatherers [M p.55-67, 70]: woodcutter (wood, forest), huntsman (food and leather from game,
forest), fisherman (food, water), farmer (grain, fertile land), clay-worker (clay, at water),
stonemason, iron miner and gold digger (stone, iron ore, gold nuggets, rock), shepherd (wool,
grassland), fruit collector (food, grassland), mushroom collector (mushrooms, forest).

Production [M p.55-67, 70]:

| Building | Trade | Makes |
|---|---|---|
| mill | miller | grain → flour |
| bakery | baker | flour + water → food |
| brewery | brewer | grain + water → beer |
| smelting works | iron smelter | wood + iron ore → iron |
| toolmaker's forge | toolsmith | iron + wood → iron tools |
| armourer's forge | armourer | wood + iron → iron armour |
| swordmaker's forge | weaponsmith | wood + iron → swords |
| goldsmith's workshop | goldsmith | wood + gold nuggets → gold |
| carpenter's workshop | wooden toolmaker | wood → wooden tools |
| furniture workshop | joiner | wood → furniture |
| spearmaker's workshop | spearmaker | wood → spears |
| bowmaker's workshop | bowmaker | wood + leather → bows |
| potter's workshop | potter | clay → crockery |
| shoemaker's workshop | shoemaker | leather → shoes |
| leather workshop | tanner | leather → leather armour |
| weaving mill | weaver | wool → tunics |
| temple | druid | mushrooms → oil |
| well | none | water |

The manual's technology chart draws no line into the tanner or the weaver.

Building costs [M p.55-67; school p.77, warehouse p.59, barracks and tower p.31-32, 65] (the
manual names wheat as a building material):

| Cost | Buildings |
|---|---|
| 3 wood, 1 leather | dwelling tent, well, carpenter's workshop |
| 3 wood, 1 wheat, 1 clay | warehouse, mill, smelting works, toolmaker's forge, goldsmith's workshop, potter's workshop, weaving mill, defence tower |
| 3 wood, 1 wheat, 2 stone | houses for two and three families, bakery, brewery, armourer's and swordmaker's forges, furniture, spearmaker's, bowmaker's and shoemaker's workshops, leather workshop, school |
| 3 wood, 7 stone | temple, barracks |

survival-test gave no manual source for the supply tent's or the gathering huts' costs.

`houses.cif` names for these buildings [D names; the pairing with the manual's names is
survival-test's reading]: dwelling tent `residence_tent`, houses `home_house` and
`home_big_house`, supply tent `stock_tent`, warehouse `stock_house`, woodcutter `woodworker_tent`,
huntsman `hunter_tent`, fisherman `fisher_tent`, farm `farmer_tent`, clay pit `clayworker_tent`,
quarry `stonecollector_tent`, iron mine `miner_house`, gold mine `gold_miner_house`, sheep farm
`shepherd_house`, fruit collector `berrycollector_house`, mushroom collector `herb_house`, well
`fountain_tent`, mill `miller_house`, bakery `baker_house`, brewery `brewery_house`, smelting works
`iron_smelter_house`, toolmaker `toolsmith_house`, armourer `weapon_smithery_armory`, swordmaker
`weaponsmithery_swords_house`, goldsmith `goldsmithery_house`, carpenter `joiner_tent`, furniture
workshop `cabinetmaker_house`, spearmaker `weaponsmithery_spears_house`, bowmaker
`weaponsmithery_bows_house`, potter `potter_house`, shoemaker `shoemaker_house`, leather workshop
`coatcutter_house`, weaving mill `webmill_house`, temple `temple`, school `school_house`, barracks
`barracks_house`, defence tower `tower_house`. Note the two spellings `weapon_smithery_` and
`weaponsmithery_`.

## Map, roads and orientation

- With a builder selected the player marks a road between two points; the marks show as blue
  stones and their number is limited. Contractors lay the road from stone. Settlers walk faster
  on roads and take one when it is quicker, even a step or two longer [M p.29, 42].
- A well may stand only on damp ground: near water, or where contractors have dug for water at a
  spot the player marked [M p.42].
- With a limited sense of direction, settlers find goods lying about, trees and gathering ground
  only within a radius of where they stand, and within that radius of any signpost they can
  follow from there, signpost to signpost. Buildings they always find. Scouts put up signposts,
  which cost nothing; a signpost's foot shows the tribe's colour [M p.25, 29].
- A scout told to clear trees round a point clears them far faster than a woodcutter, leaving no
  wood, then returns to his work [M p.25].
- A demolished building leaves half its cost and half of what it held on its ground for anyone
  to use; residents become homeless, workers and carriers are freed, students leave
  [M p.29].

## Army and defence

- A grown man who is not a carrier or scout goes to a barracks and is made a soldier, kitted
  from its armoury (a carrier must have brought the kit), giving up his trade. A discharged
  soldier leaves his kit there. The barracks cannot defend itself [M p.30-31, 65].
- Three kinds with their kit: spearman (spears, leather armour), archer (bows, tunics), swordsman
  (swords, iron armour). Three ranks, I to III; promotion costs 2 gold a rank from the stores
  [M p.30-31].
- Soldiers obey to the letter: they work no job and see to no need of their own. A hungry soldier
  eats only the beer he carries as provisions, which curbs hunger several times, or eats and
  sleeps when sent to rest [M p.30, 32].
- Strength by rank, attack / defence (survival-test also kept a reach: spearman 2, archer 8 / 12
  / 18, swordsman 1) [M p.70-71, as survival-test cited it; traditions cites those pages for the
  technology chart, so check]:

  | Kind | Rank I | Rank II | Rank III |
  |---|---|---|---|
  | spearman | 20 / 30 | 25 / 30 | 30 / 30 |
  | archer | 15 / 20 | 25 / 20 | 35 / 20 |
  | swordsman | 50 / 50 | 60 / 55 | 70 / 60 |

- The alarm bell sends every villager within earshot of a refuge into the nearest one
  (warehouse, main warehouse, defence tower) until the all-clear. A defence tower shoots at
  enemies by itself, farther and harder for each archer or villager inside, and those inside
  shoot from it too [M p.32, 65].

## Other tribes

- Missions can have computer-run neighbours and objectives [M p.33]. A tribe views the player as
  hostile, neutral or friendly, and the player's view of it may differ [M p.34].
- A tribe asks a tribute from the player's stores to think one step better of them; some cannot
  be appeased. A hostile tribe raids until paid off or beaten. Whoever is struck turns hostile to
  the striker at once [M p.33-35]. Only a friendly tribe trades [M p.44].
