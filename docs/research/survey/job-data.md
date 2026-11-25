job-data =====
# Job-system facts from the installed Cultures data (read-only survey)

Everything below was read from `D:/GOG Games/Cultures/data_l/{data,data_v,data_m}.lib`. No repository file was touched.

**Scratch tools.** All were scratch analysis, not kept (the original directory is not in the repository). They were run with `python -I`:
- `cifx.py`, subcommands:
  - `sections <lib> <entry>`: numbered section dump.
  - `fields <lib> <entry> <Section> <F1,F2..>`: one row per section.
  - `strings <lib> <entry>`: for `.sal`/`.tab`.
  - `grepall <lib> <regex> [entryre]`
  - `shapes <lib> <entryre> <cmdre>`: argument shapes with examples.
  - `cmds <lib> [entryre]`: command histogram.
- `jobgraph.py <data_v.lib>`: derived job graph, JobLevel groups and consistency notes.
- `houses_table.py <data_v.lib>`: Viking houses with names, goods and jobs resolved.
- `findtext.py <regex> <libs...>`: searches every archive entry.

The 99 creature rows and 42 house rows below were copied from tool output.

---

## 0. The SetCreature creature id is the creature's MasterJob, not its section index

The numeric id in mission `SetCreature` commands is the creature type's `MasterJob` value. It is not the CreatureType section index, and it is not "100 + index".

- **Corpus.** I checked all 19,806 `SetCreature` lines in the 67 mission scripts. Every id is the `MasterJob` of exactly one CreatureType, and `MasterJob` values are unique across all 99 types.
- **Size of the disagreement.** Under the repo's section-index/100-offset rule, 13,279 placements resolve to a different type and 6,527 agree. Examples:

| id | placements | by MasterJob (correct) | by repo rule |
|---|---|---|---|
| 180 | 3,484 | rabbit | baby_female |
| 1 | 837 | woman_01 | carrier_a_trainee |
| 55 | 816 | constructionworker_trainee | soldier_c |
| 192 | 1,172 | butterfly4 | sheep |
| 181 | 947 | brownbear | butterfly4 |

- **Text evidence.** Tutorial 1 (`i_001.cif`) places two id-55 men who are renamed Ralf and Sven, and two id-1 women. Its texts say both men are contractors and that Sven becomes a huntsman.
- **SetCreatureWork evidence.** For 703 resolvable `SetCreatureWork` assignments, the creature's job (read as MasterJob) is in the target house's `Inhabitant` list in 682 cases (see §5).
- **AI evidence.** `AI_MainTask_CreateCreatures` uses the same id space: soldier ids 0, 40–43 and 79–87.

**Repo code and docs that are wrong:**
- `src/cultures/creatures.odin:5-6` (comment) and `:82-96`: `MISSION_CREATURE_ID_OFFSET :: 100` and `mission_creature_type_index :: proc(id: int, declared_types: int) -> (index: int, ok: bool, used_offset: bool)`.
- Its callers `src/cultures/viewer_map.odin:534` and `src/cultures/semantic_checks.odin:605`.
- The test `src/cultures/mission_test.odin:195-220`.
- `CULTURES_MISSION_FORMAT.md:50-64`.

**Repo doc that is correct:** `claudedocs/CULTURES_TUTORIAL_1.md:33`.

**How to fix.** Build a `MasterJob → section` map and look ids up in it.

---

## 1. `data_v\ve_graphics\creatures\z_creature_descriptions.cif`

**File layout.** One empty `[view_only]` section comes first, then 99 `[CreatureType]` sections. The index below is the 0-based ordinal among CreatureType sections.

**Field counts:**
- Every type has `Name`, `Group`, `MasterJob`, `JobLevel`, `MasterType`, `WalkRange`, `JobWalkRange` and `WalkOn`.
- `NameText` appears 98 times.
- Other counts: `EducatesJobType` 36, `AllowsJobType` 32 (one value per line, repeated), `ForbidsJobType` 30, `Equipment` 56.

**NameText** is the 0-based row in `data_v\gg_text\ongame_creatures_eng.sal` (see §6). A leading `[ ` in that table marks the master form.

Columns: idx | Name | Group | MasterJob | JobLevel | EducatesJobType | AllowsJobType | ForbidsJobType | MasterType | JobWalkRange | WalkRange | NameText = label | Equipment

```
0  civilian                  humans  0   0  -   50,55,56,54,58,57,60,73 -   2 4      100 150  1=Civilian            -
1  carrier_a_trainee         humans  60  6  17  -        -   2 4      100 150  58=Carrier             -
2  carrier_a_master          humans  17  6  -   72       60  2 4 64   100 150  59=[ Carrier           -
3  berrycollector_trainee    humans  52  2  9   -        -   2 4      60  150  2=Fruit Collector      1 2
4  berrycollector_master     humans  9   3  -   -        52  2 4 64   60  150  3=[ Fruit Collector    1 2
5  woodworker_trainee        humans  50  0  7   -        -   2 4      100 150  28=Woodcutter          1 2
6  woodworker_master         humans  7   1  -   59       50  2 4 64   100 150  29=[ Woodcutter        1 2
7  stonecollector_trainee    humans  51  0  8   -        -   2 4      100 150  36=Stonemason          1 2
8  stonecollector_master     humans  8   1  -   91       51  2 4 64   100 150  37=[ Stonemason        1 2
9  herb collector_trainee    humans  53  2  10  -        -   2 4      100 150  4=Mushroom Collector   1 2
10 herb collector_master     humans  10  3  -   90       53  2 4 64   100 150  5=[ Mushroom Collector 1 2
11 constructionworker_trainee humans 55  0  11  -        -   2 4      100 150  60=Building constructor -
12 constructionworker_master humans  11  1  -   -        55  2 4 64   100 150  61=[ Building constr.  -
13 hunter_master             humans  12  1  -   65,63    56  2 4 64   100 150  17=[ Huntsman          1 2
14 hunter_trainee            humans  56  0  12  -        -   2 4      100 150  16=Huntsman            1 2
15 farmer_trainee            humans  58  0  15  -        -   2 4      30  150  6=Farmer               1 2
16 farmer_master             humans  15  1  -   61,52,53 58  2 4 64   30  150  7=[ Farmer             1 2
17 clayworker_trainee        humans  57  0  14  -        -   2 4      100 150  34=Clay-worker         1 2
18 clayworker_master         humans  14  1  -   68,66,51 57  2 4 64   100 150  35=[ Clay-worker       1 2
19 fisher_trainee            humans  54  0  13  -        -   2 4      100 150  18=Fisherman           1 2
20 fisher_master             humans  13  1  -   -        54  2 4 64   100 150  19=[ Fisherman         1 2
21 miller_trainee            humans  61  2  18  -        -   2 4      100 150  8=Miller               1 2
22 miller_master             humans  18  3  -   62       61  2 4 64   100 150  9=[ Miller             1 2
23 baker_trainee             humans  62  2  19  -        -   2 4      100 150  10=Baker               1 2
24 baker_master              humans  19  3  -   92       62  2 4 64   100 150  11=[ Baker             1 2
25 joiner_trainee            humans  59  0  16  -        -   2 4      100 150  30=Joiner              1 2
26 joiner_master             humans  16  1  -   64,77    59  2 4 64   100 150  31=[ Joiner            1 2
27 shepherd_master           humans  20  3  -   71       63  2 4 64   100 150  23=[ Shepherd          1 2
28 shepherd_trainee          humans  63  2  20  -        -   2 4      100 150  22=Shepherd            1 2
29 ironminer_trainee         humans  66  2  21  -        -   2 4      100 150  42=Iron ore miner      1 2
30 ironminer_master          humans  21  3  -   74       66  2 4 64   100 150  43=[ Iron ore miner    1 2
31 coatcutter_trainee        humans  70  2  25  -        -   2 4      100 150  24=Tanner              1 2
32 coatcutter_master         humans  25  3  -   -        70  2 4 64   100 150  25=[ Tanner            1 2
33 toolsmith_trainee         humans  67  4  22  -        -   2 4      100 150  40=Toolsmith           1 2
34 toolsmith_master          humans  22  5  -   -        67  2 4 64   100 150  41=[ Toolsmith         1 2
35 cabinetmaker_master       humans  28  3  -   -        64  2 4 64   100 150  33=[ Cabinetmaker      1 2
36 cabinetmaker_trainee      humans  64  2  28  -        -   2 4      100 150  32=Cabinetmaker        1 2
37 potter_trainee            humans  68  2  23  -        -   2 4      100 150  38=Potter              1 2
38 potter_master             humans  23  3  -   -        68  2 4 64   100 150  39=[ Potter            1 2
39 shoemaker_trainee         humans  65  2  26  -        -   2 4      100 150  26=Shoemaker           1 2
40 shoemaker_master          humans  26  3  -   70       65  2 4 64   100 150  27=[ Shoemaker         1 2
41 merchant_trainee          humans  72  7  -   -        -   2 4      100 150  62=Merchant            4
42 scout_trainee             humans  73  8  -   -        -   2 4      100 150  63=Scout               4
43 ironsmelter_trainee       humans  74  4  31  -        -   2 4      100 150  44=Iron smelter        1 2
44 ironsmelter_master        humans  31  5  -   67,76,78 74  2 4 64   100 150  45=[ Iron smelter      1 2
45 bowmaker_trainee          humans  75  4  32  -        -   2 4      100 150  50=Bowmaker            1 2
46 bowmaker_master           humans  32  5  -   -        75  2 4 64   100 150  51=[ Bowmaker          1 2
47 armorsmith_trainee        humans  76  4  33  -        -   2 4      100 150  52=Armourer            1 2
48 armorsmith_master         humans  33  5  -   -        76  2 4 64   100 150  53=[ Armourer          1 2
49 weaponsmith_trainee       humans  78  4  35  -        -   2 4      100 150  54=Weapon smith        1 2
50 weaponsmith_master        humans  35  5  -   -        78  2 4 64   100 150  55=[ Weapon smith      1 2
51 weaponmaker_trainee       humans  77  4  34  -        -   2 4      100 150  56=Spearmaker          1 2
52 weaponmaker_master        humans  34  5  -   75       77  2 4 64   100 150  57=[ Spearmaker        1 2
53 soldier_a                 humans  82  9  83  -        -   2 4 128  100 150  64=Swordsman I         -
54 soldier_b                 humans  83  9  84  -        -   2 4 128  100 150  65=Swordsman II        -
55 soldier_c                 humans  84  9  -   -        -   2 4 128  100 150  66=Swordsman III       -
56 spearman_a                humans  85  9  86  -        -   2 4 128  100 150  67=Spearsman I         -
57 spearman_b                humans  86  9  87  -        -   2 4 128  100 150  68=Spearsman II        -
58 spearman_c                humans  87  9  -   -        -   2 4 128  100 150  69=Spearsman III       -
59 archer_a                  humans  79  9  80  -        -   2 4 128  100 150  70=Archer I            -
60 archer_b                  humans  80  9  81  -        -   2 4 128  100 150  71=Archer II           -
61 archer_c                  humans  81  9  -   -        -   2 4 128  100 150  72=Archer III          -
62 druid_master              humans  36  3  -   -        90  2 4 64   100 150  15=[ Druid             -
63 druid_trainee             humans  90  2  36  -        -   2 4      100 150  14=Druid               -
64 brewer_trainee            humans  92  4  38  -        -   2 4      100 150  12=Brewer              1 2
65 brewer_master             humans  38  5  -   -        92  2 4 64   100 150  13=[ Brewer            1 2
66 weaver_trainee            humans  71  2  27  -        -   2 4      100 150  20=Weaver              1 2
67 weaver_master             humans  27  3  -   -        71  2 4 64   100 150  21=[ Weaver            1 2
68 goldminer_trainee         humans  91  2  37  -        -   2 4      100 150  46=Gold digger         1 2
69 goldminer_master          humans  37  3  -   93       91  2 4 64   100 150  47=[ Gold digger       1 2
70 goldsmith_trainee         humans  93  4  39  -        -   2 4      100 150  48=Goldsmith           1 2
71 goldsmith_master          humans  39  5  -   -        93  2 4 64   100 150  49=[ Goldsmith         1 2
72 indian archer             humans  40  9  -   -        -   2 4 128  100 150  70=Archer I            -
73 indian spearman           humans  42  9  -   -        -   2 4 128  100 150  67=Spearsman I         -
74 indian soldier            humans  41  9  -   -        -   2 4 128  100 150  64=Swordsman I         -
75 escimo spearman           humans  43  9  -   -        -   2 4 128  100 150  67=Spearsman I         -
76 woman_01                  humans  1   0  -   -        -   2 8      200 200  73=Woman               -
77 girl_00                   humans  3   0  -   -        -   2 8 16   100 150  74=Girl                -
78 boy_00                    humans  2   0  -   -        -   2 4 16   100 150  75=Boy                 -
79 baby_male                 humans  4   0  -   -        -   2 4 32   100 150  77=Babyboy             -
80 baby_female               humans  5   0  -   -        -   2 8 32   100 150  76=Babygirl            -
81 butterfly4   animals 192 0 - - - 1  20 30  78=Butterfly   -
82 butterfly2   animals 191 0 - - - 1  20 30  78             -
83 moskitoes    animals 195 0 - - - 1  20 30  79=Mosquito    -
84 rabbit       rabbits 180 0 - - - 1  20 30  80=Rabbit      -
85 snow_rabbit  rabbits 179 0 - - - 1  20 30  80            -
86 muli         animals 184 0 - - - 1  50 100 81=Mule        -
87 fish 05      fishes  190 0 - - - 1  40 40  82=Fish        -
88 fish 02      fishes  187 0 - - - 1  40 40  82            -
89 fish 03      fishes  188 0 - - - 1  40 40  82            -
90 fish 04      fishes  189 0 - - - 1  40 40  82            -
91 fish 01      fishes  186 0 - - - 1  40 40  82            -
92 sheep        sheeps  185 0 - - - 1  60 80  83=Sheep       -
93 sheepnude    animals 193 0 - - - 1  60 80  83            -
94 boar         boars   194 0 - - - 1  60 60  84=Boar        -
95 brownbear    animals 181 0 - - - 1  55 80  85=Bear        -
96 icebear      animals 182 0 - - - 1  55 80  85            -
97 bison        animals 196 0 - - - 1  55 80  86=Oxen        -
98 escimo archer humans 44  9 - - - 2 4 128 100 150  (no NameText)  -
```

**Soldier combat stats** (`AttackDefense a d` / `AttackRange r 12`):

| Type | AttackDefense | AttackRange |
|---|---|---|
| soldier_a / b / c | 50 50 / 60 55 / 70 60 | 1 |
| spearman_a / b / c | 20 30 / 25 30 / 30 30 | 2 |
| archer_a / b / c | 15 20 / 25 20 / 35 20 | 8 / 12 / 18 |
| indian archer | 20 15 | 12 |
| indian spearman | 20 20 | 2 |
| indian soldier | 60 30 | 1 |
| escimo spearman | 25 30 | 2 |
| escimo archer | 1 20 | 8 |

**MasterType flags (inferred from the pattern, not documented):**
- 1 = animal, 2 = human, 4 = male, 8 = female.
- 16 = child, 32 = baby, 64 = master (has a certificate), 128 = soldier.

**Equipment (guess).** Values are `1 2` on craftsmen, `4` on merchant and scout, and absent on civilian, carriers, constructors, druids and soldiers. A plausible reading is 1 = wooden tools, 2 = iron tools, 4 = shoes, matching the manual's "bonus objects". This is unconfirmed.

### Derived job graph (from `jobgraph.py`)

**Every trainee is consistent with its master.** Each trainee T has `EducatesJobType` M. The creature type whose MasterJob is M has `ForbidsJobType` T. In other words, a master cannot re-take its own trainee job.

**Masters and what they unlock.** Format: master job id → trainee job ids it allows.
- 7 woodcutter → 59 joiner
- 8 stonemason → 91 gold digger
- 9 fruit collector → none
- 10 mushroom collector → 90 druid
- 11 constructor → none
- 12 huntsman → 65 shoemaker, 63 shepherd
- 13 fisher → none
- 14 clay-worker → 68 potter, 66 iron miner, 51 stonemason
- 15 farmer → 61 miller, 52 fruit collector, 53 mushroom collector
- 16 joiner → 64 cabinetmaker, 77 spearmaker (`weaponmaker`)
- 17 carrier → 72 merchant
- 18 miller → 62 baker
- 19 baker → 92 brewer
- 20 shepherd → 71 weaver
- 21 iron miner → 74 iron smelter
- 22 toolsmith → none
- 23 potter → none
- 25 tanner (`coatcutter`) → none
- 26 shoemaker → 70 tanner
- 27 weaver → none
- 28 cabinetmaker → none
- 31 iron smelter → 67 toolsmith, 76 armourer, 78 weapon smith (swords)
- 32 bowmaker → none
- 33 armourer → none
- 34 spearmaker → 75 bowmaker
- 35 weapon smith → none
- 36 druid → none
- 37 gold digger → 93 goldsmith
- 38 brewer → none
- 39 goldsmith → none

**Trainee → who allows it:**
- civilian (0) allows 50, 54, 55, 56, 57, 58, 60, 73.
- 51←14, 52←15, 53←15, 59←7, 61←15, 62←18, 63←12.
- 64←16, 65←12, 66←14, 67←31, 68←14, 70←26, 71←20.
- 72←17, 74←21, 75←34, 76←31, 77←16, 78←31.
- 90←10, 91←8, 92←19, 93←37.
- Every trainee has exactly one allowing source.

**Starting trades** (civilian `AllowsJobType`): 50 woodcutter, 55 constructor, 56 huntsman, 54 fisherman, 58 farmer, 57 clay-worker, 60 carrier, 73 scout. Stonemason (51) is **not** a starting trade; it needs a clay-worker master.

**Jobs with no master form:**
- 72 merchant (JobLevel 7): no EducatesJobType; allowed by carrier master 17.
- 73 scout (JobLevel 8): no EducatesJobType; allowed by civilian.

**Soldier chains** (via EducatesJobType; none of them has Allows or Forbids):
- 82 → 83 → 84 (swordsman I–III)
- 85 → 86 → 87 (spearsman I–III)
- 79 → 80 → 81 (archer I–III)
- Tribal soldiers 40–44 have no chain.
- No `AllowsJobType` leads to any soldier job. Per the help text, soldiers are recruited in the barracks from equipment, and gold promotes a soldier by at most 2 ranks.

**Unused job ids** (no CreatureType): 6, 24, 29, 30, 45–49, 69, 88, 89, 183. A guess is that 24/69 were a removed tailor master/trainee, since `tailor_house` exists with no inhabitants.

---

## 2. `data_v\vg_logic\jobs\jobdescription.cif` (complete)

The file has 10 `[JobDescription]` sections, listed in file order:

| # | Job | Motivate | Energy | Condition | JobEducationValue |
|---|---|---|---|---|---|
| 0 | 9 | 0 0 | 20 | 20 | 10 |
| 1 | 8 | 0 0 | 20 | 20 | 1 |
| 2 | 6 | 0 0 | 20 | 20 | 5 |
| 3 | 7 | 0 0 | 20 | 20 | 1 |
| 4 | 0 | 0 0 | 20 | 20 | 20 |
| 5 | 1 | 0 0 | 20 | 20 | 5 |
| 6 | 2 | 0 20 | 20 | 20 | 15 |
| 7 | 3 | 0 20 | 20 | 20 | 5 |
| 8 | 4 | 20 20 | 20 | 20 | 10 |
| 9 | 5 | 20 20 | 20 | 20 | 5 |

**Inference: `Job` is the JobLevel.** Job takes values 0–9, exactly the JobLevel range. Supporting evidence:
- JobEducationValue is high for trainee tiers and 5 for master tiers: 20/5 for levels 0/1, 15/5 for 2/3, 10/5 for 4/5.
- `Motivate` tracks the "Needs" lines in the building help text (`text_200.txt`):
  - Levels 0/1 (Motivate 0 0) list food and sleep.
  - Levels 2/3 (Motivate 0 20) add conversation.
  - Levels 4/5 (Motivate 20 20) add religion.
  - The only exception: the iron smelter (level 4) help omits religion.
- A guess from that: the first Motivate value relates to religion and the second to conversation.
- The meaning of `JobEducationValue` (experience rate or threshold) is not stated anywhere in the data.

**JobLevel → trades:**
- **0:** civilian, woman, girl, boy, babies, animals; trainees 50 woodcutter, 51 stonemason, 54 fisher, 55 constructor, 56 huntsman, 57 clay-worker, 58 farmer, 59 joiner. Joiner is level 0 even though it needs a woodcutter master.
- **1:** masters 7, 8, 11, 12, 13, 14, 15, 16.
- **2:** trainees 52, 53, 61, 62, 63, 64, 65, 66, 68, 70, 71, 90, 91.
- **3:** masters 9, 10, 18, 19, 20, 21, 23, 25, 26, 27, 28, 36, 37.
- **4:** trainees 67, 74, 75, 76, 77, 78, 92, 93.
- **5:** masters 22, 31, 32, 33, 34, 35, 38, 39.
- **6:** carriers 60/17.
- **7:** merchant 72.
- **8:** scout 73.
- **9:** all soldiers (79–87, 40–44).

---

## 3. `data_v\vg_logic\tribes\tribes.cif`, TribeId 0 and 1 (Vikings)

Sections are `[TribeDescription]` #0–#4 with TribeId 0–4.

**AllowedHouses (39 houses, identical for tribes 0 and 1):** residence_tent, woodworker_tent, hunter_tent, stonecollector_tent, fisher_tent, stock_tent, joiner_tent, farmer_tent, clayworker_tent, fountain_tent, shepherd_house, toolsmith_house, iron_smelter_house, stock_house, berrycollector_house, potter_house, miner_house, miller_house, baker_house, shoemaker_house, home_house, coatcutter_house, tailor_house, school_house, cabinetmaker_house, weaponsmithery_bows_house, weaponsmithery_spears_house, weaponsmithery_swords_house, barracks_house, herb_house, temple, gold_miner_house, brewery_house, webmill_house, goldsmithery_house, tower_house, home_big_house, weapon_smithery_armory, merchant_house.

**AllowedJobs:** `0 99`. Inferred to be an inclusive range of job ids.

**StartHouses:** fisher_tent, hunter_tent, clayworker_tent, residence_tent, woodworker_tent, farmer_tent, stock_tent, school_house, barracks_house.

**JobsAllowsHouse `<master job id> "<house>"` (tribe-wide house unlock), checked against the master's AllowsJobType:**

| Master job | Houses unlocked | Trainee jobs those houses employ | Matches AllowsJobType? |
|---|---|---|---|
| 12 hunter | shoemaker_house, shepherd_house | 65, 63 | ✓ |
| 26 shoemaker | coatcutter_house | 70 | ✓ |
| 20 shepherd | webmill_house | 71 | ✓ |
| 14 clay-worker | stonecollector_tent, miner_house, potter_house | 51, 66, 68 | ✓ |
| 8 stonemason | gold_miner_house | 91 | ✓ |
| 37 gold digger | goldsmithery_house | 93 | ✓ |
| 21 iron miner | iron_smelter_house | 74 | ✓ |
| 31 iron smelter | toolsmith_house, weapon_smithery_armory, weaponsmithery_swords_house | 67, 76, 78 | ✓ |
| 7 woodcutter | joiner_tent | 59 | ✓ |
| 16 joiner | cabinetmaker_house, weaponsmithery_spears_house | 64, 77 | ✓ |
| 34 spearmaker | weaponsmithery_bows_house | 75 | ✓ |
| 15 farmer | miller_house, berrycollector_house, herb_house | 61, 52, 53 | ✓ |
| 15 farmer | fountain_tent | none (well has no workers) | outlier |
| 18 miller | baker_house | 62 | ✓ |
| 19 baker | brewery_house | 92 | ✓ |
| 10 mushroom collector | temple | 90 | ✓ |
| 32 bowmaker | tower_house | archers 79–81 | outlier: bowmaker allows no job |
| 17 carrier | stock_house | carriers | outlier: carrier allows 72 merchant, but merchant_house has no rule |

**HouseNeedsHouses** (inferred: the first house needs all the following ones to exist):
- `"home_house" "residence_tent" "potter_house"`
- `"home_big_house" "home_house" "cabinetmaker_house"`

**Allowed but never reachable from data:** tailor_house and merchant_house are in AllowedHouses but are neither StartHouses nor unlocked by any rule. Neither has an `Inhabitant`. They may be unused (unverified).

**OverlayRange `<a> <b> <c>`** (meaning unknown), tribe 0:
`5 0 0`, `8 1 1`, `7 2 2`, `9 3 3`, `10 4 4`, `11 5 5`, `6 6 8`, `0 0 4`, `1 6 6`, `2 7 7`, `3 8 8`, `12 20 21`.

**The only difference between tribe 0 and tribe 1** (checked with `diff`): tribe 1 lacks `OverlayRange 12 20 21`. No mission script ever assigns TribeId 1 (see §5).

**Other tribes, for reference:**

| TribeId | Tribe | AllowedJobs ranges | Notes |
|---|---|---|---|
| 2 | Maya | 0–39, 50–99 | ColorReplacement "Maya_Colors" |
| 3 | Eskimo | 0–39, 50–78, 90–99, 43–43 | 44 (escimo archer) is not allowed |
| 4 | Indian | 0–39, 50–78, 90–99, 40–42 | |

Tribes 2–4 have StartHouses = AllowedHouses and no JobsAllowsHouse rules.

---

## 4. `data_v\ve_graphics\houses\houses.cif` (Viking houses) and `goods.cif`

**Goods. `Stock` good ids are goods.cif `Type` values, not section indices.** This is inferred, but every input/output pair matches the help text, for example:
- joiner_tent: in 1 (Wood) → out 12 = Tools A (wooden tools).
- toolsmith_house: in 19 (Iron) → out 13 = Tools B. Read as section indices, these would be sword and Gold ore.
- gold_miner_house: out 5 = Gold ore.

`AddHouseStock` in mission scripts names goods by their goods.cif `Name` instead (for example "Tools B").

Columns: goods section index | Name | Type | NameText row in `ongame_goods_eng.sal` (4 rows per good) = English name.

```
0 Stone T0 NT0 stone         1 Wood T1 NT4 wood            2 Food T2 NT8 food            3 Clay T3 NT12 clay
4 Pelt T4 NT16 leather       5 Cadaver T27 NT20 cadaver    6 Grain T6 NT24 wheat         7 Flour T7 NT28 flour
8 Water T8 NT32 water        9 Wool T9 NT36 wool           10 Tools A T12 NT40 wooden tool  11 Tools B T13 NT44 iron tool
12 Iron ore T10 NT48 iron ore 13 Gold ore T5 NT52 goldnugget 14 Clothing A T14 NT56 leather armour 15 Clothing B T15 NT60 tunic
16 Furniture T17 NT68        17 Crockery T18 NT72          18 Iron T19 NT76              19 sword T22 NT80
20 spear T20 NT84            21 bow T21 NT88               22 armor T23 NT92 iron armour 23 herbs T24 NT96 mushroom
24 incense T25 NT100 oil     25 Gold T11 NT104 gold        26 beer T26 NT108             27 Boots T16 NT64 shoes
```

**Type → name (for Stock):** 0 Stone, 1 Wood, 2 Food, 3 Clay, 4 Pelt, 5 Gold ore, 6 Grain, 7 Flour, 8 Water, 9 Wool, 10 Iron ore, 11 Gold, 12 Tools A, 13 Tools B, 14 Clothing A, 15 Clothing B, 16 Boots, 17 Furniture, 18 Crockery, 19 Iron, 20 spear, 21 bow, 22 sword, 23 armor, 24 herbs, 25 incense, 26 beer, 27 Cadaver.

**House section layout:**
- houses.cif has 73 `[House]` sections. Indices 0–41 are Viking (`GroupName "houses"`); 42–72 are Maya, Eskimo and Indian.
- **Stock format:** `Stock <0=in|1=out> <goodType> <capacity> <f> <0> <0>`. The in/out reading is inferred. `f` is 1 on most outputs and 0 on inputs, but 0 on the outputs Boots, tailor Clothing B, armor and Gold. Its meaning is unknown.
- **NameText:** row in `ongame_houses_eng.sal`. Row n is the name; row n+1 is the indefinite form.
- **OnlineHelpJump `200 N`:** anchor N in `data_v\fhll_data\text_200.txt`.

```
0  residence_tent         "Dwelling tent"        Level 0  Inh -                         NoW (absent) Stock in Food cap5               Prod -      BT 30 CS0
1  woodworker_tent        "Woodcutter's tent"    Level (absent) Inh 50,7                NoW 3    out Wood 20                        Prod 100 10 BT 30 CS0
2  hunter_tent            "Huntsman's tent"      Level 0  Inh 56,12                     NoW 3    out Pelt 20; out Food 20           Prod 100 25 BT 30 CS0
3  stonecollector_tent    "Stonemason's tent"    Level 0  Inh 51,8                      NoW 3;3 (declared twice) out Stone 20       Prod 100 25 BT 30 CS0
4  fisher_tent            "Fisherman's tent"     Level 0  Inh 54,13                     NoW 3    out Food 20                        Prod 100 25 BT 30 CS0
5  stock_tent             "Supply tent"          Level 1  Inh 60,17,79,80,81            NoW 3    -                                  Prod -      BT 30 CS0 State 2 4 8
6  joiner_tent            "Carpenter's workshop" Level 0  Inh 59,16                     NoW (absent) in Wood 10; out Tools A 20     Prod 100 50 BT 30 CS0
7  farmer_tent            "Farm"                 Level 0  Inh 58,15                     NoW 3    out Grain 20                       Prod 75 17  BT 30 CS0
8  clayworker_tent        "Clay-worker's tent"   Level 0  Inh 57,14                     NoW 3    out Clay 20                        Prod 100 25 BT 30 CS0
9  shepherd_house         "Shepherd's hut"       Level 1  Inh 63,20                     NoW 1    out Wool 20                        Prod -      BT 32 CS1
10 toolsmith_house        "Toolmaker's forge"    Level 3  Inh 67,22                     NoW (absent) in Wood 10; in Iron 10; out Tools B 20  Prod 100 50 BT 32 CS1
11 iron_smelter_house     "Iron smelting works"  Level 2  Inh 74,31                     NoW (absent) in Iron ore 10; in Wood 10; out Iron 20 Prod 100 50 BT 32 CS1
12 stock_house            "Warehouse"            Level 2  Inh 60,17,79,80,81            NoW 5    -                                  Prod -      BT 33 CS1 State 2 4 8 128
13 berrycollector_house   "Fruit farm"           Level 1  Inh 52,9                      NoW 1    out Food 20                        Prod -      BT 28 CS1
14 potter_house           "Potter's workshop"    Level 1  Inh 68,23                     NoW (absent) in Clay 10; out Crockery 20    Prod 100 50 BT 30 CS1
15 miner_house            "Iron mine"            Level 1  Inh 66,21                     NoW 3    out Iron ore 20                    Prod 100 50 BT 30 CS1
16 miller_house           "Mill"                 Level 1  Inh 61,18                     NoW (absent) in Grain 10; out Flour 20      Prod 100 34 BT 30 CS1
17 baker_house            "Bakery"               Level 2  Inh 62,19                     NoW (absent) in Flour 10; in Water 10; out Food 20  Prod 100 100 BT 30 CS2
18 shoemaker_house        "Shoemaker's workshop" Level 3  Inh 65,26                     NoW (absent) in Pelt 10; out Boots 20 (f0)  Prod 100 50 BT 30 CS2
19 home_house             "House for two families"   Level 1 Inh -                      NoW (absent) in Food 10                     Prod -      BT 30 CS2 State 1 4
20 fountain_tent          "Well"                 Level 0  Inh -                         NoW (absent) out Water 5                    Prod -      BT 30 CS0 State 16 4
21 coatcutter_house       "Leather workshop"     Level 1  Inh 70,25                     NoW (absent) in Pelt 10; out Clothing A 20  Prod 50 17  BT 30 CS2
22 tailor_house           "Tailor's workshop"    Level 2  Inh -                         NoW (absent) in Wool 10; out Clothing B 20 (f0) Prod 100 50 BT 30 CS2 (no help jump)
23 school_house           "School"               Level 2  Inh -                         NoW 3    -                                  Prod -      BT 30 CS2 State 2 4 32
24 cabinetmaker_house     "Furniture workshop"   Level 1  Inh 64,28                     NoW (absent) in Wood 10; out Furniture 20   Prod 100 50 BT 30 CS2
25 weaponsmithery_bows_house   "Bowmaker's workshop"  Level 2 Inh 75,32                 NoW (absent) in Wood 10; in Pelt 10; out bow 20   Prod 100 50 BT 30 CS2
26 weaponsmithery_spears_house "Spearmaker's workshop" Level 1 Inh 77,34                NoW (absent) in Wood 10; out spear 20       Prod 50 17  BT 30 CS2
27 weaponsmithery_swords_house "Swordmaker's forge"   Level 3 Inh 78,35                 NoW (absent) in Wood 10; in Iron 10; out sword 20  Prod 100 50 BT 30 CS2
28 weapon_smithery_armory "Armourer's forge"     Level 3  Inh 76,33                     NoW (absent) in Wood 10; in Iron 10; out armor 20 (f0) Prod 100 50 BT 30 CS2
29 barracks_house         "Barracks"             Level 2  Inh 60,17                     NoW 5    in spear,Clothing A,bow,Clothing B,sword,armor,Gold,beer cap100 each  Prod - BT 30 CS4 State 2 4 64
30 herb_house             "Mushroom collector's hut" Level 2 Inh 53,10                  NoW 1    out herbs 20                       Prod 100 34 BT 30 CS1
31 temple                 "Temple"               Level 2  Inh 90,36                     NoW (absent) in herbs 10; out incense 20    Prod 100 50 BT 30 CS4
32 brewery_house          "Brewery"              Level 2  Inh 92,38                     NoW (absent) out beer 20; in Grain 10; in Water 10 Prod 100 50 BT 30 CS2
33 gold_miner_house       "Gold mine"            Level 2  Inh 91,37                     NoW 3    out Gold ore 20                    Prod 100 50 BT 30 CS1
34 webmill_house          "Weaving mill"         Level 1  Inh 71,27                     NoW 3    out Clothing B 20; in Wool 10      Prod 100 50 BT 30 CS1
35 home_big_house         "House for three families" Level 2 Inh -                      NoW (absent) in Food 15                     Prod -      BT 30 CS2 State 1 4
36 goldsmithery_house     "Goldsmith's workshop" Level 3  Inh 93,39                     NoW (absent) in Wood 10; in Gold ore 10; out Gold 20 (f0) Prod 100 50 BT 32 CS1
37 tower_house            "Defence tower"        Level 1  Inh 79,80,81                  NoW 3    -                                  Prod -      BT 30 CS1 State 2 4 128
38 merchant_house         "Merchant's house"     Level 1  Inh -                         NoW (absent) -                              Prod -      BT 32 CS1 (no help jump)
39 headquarter_house      "Main warehouse"       Level 2  Inh 60,17,79,80,81            NoW 5    -   Prod -  BT (absent) CS4 State 2 4 8 128
40 headquarter_ship_house "Main stock house"     Level 2  Inh 60,17,79,80,81            NoW 5    -   Prod -  BT (absent) CS4
41 headquarter_tent_house "Main stock house"     Level 2  Inh 60,17,79,80,81            NoW 5    -   Prod -  BT (absent) CS4
```

**NumberOfWorkers: the data show a correlation only, not a rule.** Compared with the building help (`text_200.txt`):
- **NoW absent** (workshops) goes with "Workers: 1 X; Carriers: max. 1".
- **NoW 1** (shepherd, fruit farm, mushroom hut) goes with "1 worker, no carriers".
- **NoW 3** on gatherer houses (woodcutter, hunter, stone, fisher, farm, clay, iron mine, gold mine) goes with "max. 3 <workers>".
- **NoW 3/5** on storage and barracks goes with carriers: supply tent max 3; warehouse, barracks and main warehouse max 5.
- **Contradictions:**
  - webmill_house has NoW 3, but the help says "1 tailor, max 1 carrier".
  - tower_house has NoW 3 with archers as inhabitants, but the help says "Workers: -".
  - school_house has NoW 3 and no inhabitants. The manual says up to 3 Vikings can study at once.
- **Workshop carrier slots appear in no `Inhabitant` list** (60/17 are inhabitants only of storage, barracks and HQ). I did not find where they are defined.

**Other house fields:**
- **State flags (guess):** 1 = dwelling, 2 = building/workplace, 8 = storage, 16 = well, 32 = school, 64 = barracks, 128 = garrisoned or defensive; 512/1024 appear on non-Viking houses.
- **ConstructionSet ↔ help "Building costs":**
  - CS0 = 3 wood, 1 pelt.
  - CS1 = 3 wood, 1 wheat, 1 clay (the help says pelt for the iron smelter and gold mine).
  - CS2 = 3 wood, 1 wheat, 2 stone.
  - CS4 = 3 wood, 7 stone.
  - The table defining the sets was not found in the data files.
- **Production `a b`** and **Level:** meaning unknown. Level is not JobLevel.

---

## 5. Mission scripts (`data_m.lib`)

**Corpus.** 67 scripts, meaning every top-level `data_m\*.cif` with a `[Control]` section:
- c1_01_a … c1_13_a
- f_001 … f_012, plus f_003_e, f_005_e, f_008_e, f_010_e, f_011_e
- i_001 … i_004
- m_001_a, and m_002 … m_020 both with and without the `_a` suffix (some pairs, such as m_014 / m_014_a, duplicate each other)
- m_015 (no `_a` file)
- s_001

The frequencies below count all 67 files, so duplicated pairs inflate them. The repo doc counts only the 29 `_a` scripts. Section names are `[Control]`, `[StartUp]`, `[Mission]` and `[AI]`.

### SetCreature
- **Form:** `SetCreature <player> <creatureId = MasterJob> <x> <y> <n>` in `[StartUp]`.
- **Count:** 19,806 lines in all 67 files. 19,805 have 6 tokens; one has no `<n>` (`m_018_a.cif: SetCreature 5 55 33 79`).
- **`<n>`:** 1 in 19,803 lines. The two exceptions are `c1_02_a: SetCreature 255 190 182 40 10` and `c1_04_a: SetCreature 255 190 240 224 30`, both fish placements. Meaning unknown; a count is a guess. [Since verified: it is the number of creatures created, production/animal_trades.md §2.2 and §7.]
- **Players:** 0:1191, 1:1397, 2:1002, 3:692, 4:235, 5:131, 255:15158 (255 = wildlife/neutral).
- **Id histogram:**
  - Settlers: 0:199 1:837 2:105 3:100 4:25 5:24
  - Masters 7–39: 7:42 8:1 9:27 10:2 11:71 12:59 13:62 14:5 15:27 16:2 17:92 18:8 19:8 20:2 21:2 23:2 26:2 27:2 31:1 32:1 33:1 34:1 35:2 36:12 37:7 38:2 39:7
  - Tribal soldiers: 40:25 41:25 42:17 43:82
  - Trainees 50–93: 50:54 51:35 52:17 53:9 54:30 55:816 56:26 57:65 58:116 59:16 60:37 61:70 62:58 63:8 64:6 65:17 66:29 67:8 68:8 70:8 71:8 72:6 73:16 74:8 75:15 76:8 77:16 78:8 90:9 91:8 92:12 93:8
  - Viking soldiers: 79:353 80:30 81:57 82:350 83:23 84:41 85:275 86:36 87:39
  - Animals: 179:464 180:3484 181:947 182:169 185:1120 186:177 187:635 188:142 189:71 190:4411 191:307 192:1172 193:10 194:1056 195:368 196:625
  - Every id is a MasterJob value.
- **Examples:** `i_001: SetCreature 0 55 51 118 1`, `i_002: SetCreature 0 12 51 118 1`, `SetCreature 0 73 56 128 1`.
- **Starting jobs can be masters directly:** i_002 starts with hunter master 12 (Sven), three farmer masters 15 and constructor masters 11.

### Per-creature follow-ups
All of these address a creature by its placement cell `<x> <y>`. I cross-checked them against same-file `SetCreature` and `SetHouse` cells.

**`SetCreatureWork <cx> <cy> <hx> <hy>`** (assign a workplace): 708 lines in 40 files.
- 708/708 creature cells match a SetCreature.
- 703/708 house cells match a SetHouse. The 5 misses are all clay-worker trainees in `m_003_a.cif`.
- In 682 of the 703, the creature's MasterJob is in the house's `Inhabitant` list, for example 108× 58 → farmer_tent, 67× 61 → miller_house, 57× 57 → clayworker_tent, 44× 50 → woodworker_tent, 7× 60 → headquarter_house, 11× 79/80 → tower_house.
- The 21 exceptions:
  - Civilians, boys, girls and babies sent to school_house, barracks_house or cabinetmaker_house (mostly m_014 / m_014_a).
  - A woman at fisher_tent (f_008_e).
  - A civilian at farmer_tent (i_004).
  - Merchant 72 at an HQ (f_007, i_004).
  - Spearmaker trainee 77 at headquarter_tent_house (m_007 / m_007_a).
  - Carrier trainee 60 at a temple.
- Examples: `i_002: SetCreatureWork 50 121 57 146` (farmer master → farmer_tent), `c1_03_a: SetCreatureWork 232 58 228 56`.

**`SetCreatureHome <cx> <cy> <hx> <hy>`**: 26 lines in 8 files; all match a creature and a house. Homes are residence_tent, home_house or indians_home. Example: `i_002: SetCreatureHome 50 121 66 144`.

**`SetCreaturePartner <cx> <cy> <px> <py>`**: 14 lines in 4 files; both cells are creatures. Example: `i_002: SetCreaturePartner 58 120 50 121`.

**`SetCreatureName <cx> <cy> <textId>`**: 116 lines in 26 files.
- textId indexes the mission's text file. Control `TextFile "data_m\I_002_txt.ini"` maps to `data_m\i_002_txt.cif` `[text]`, where `sn <id> "<str>"` sets the id and each following `s` line takes the next id.
- Example: `i_001: SetCreatureName 51 118 11` resolves to Sven (`sn 10 "Ralf"` followed by `s "Sven"`).

### Allow/forbid rules (all in `[StartUp]`)

**`ForbidJob <player> <jobId>`**: 172 lines.
- Always player 0, in 12 files: c1_01_a, c1_02_a, c1_03_a, f_003_e, f_005_e, f_008_e, f_010_e, f_011_e, i_001–i_004. The plain f_003 etc. have none.
- Id histogram: 17:1 50:4 51:4 52:5 53:5 54:2 57:4 58:2 59:9 60:1 61:1 62:1 63:6 64:9 65:9 66:7 67:12 68:9 70:10 71:6 72:2 74:7 75:11 76:7 77:10 78:7 90:5 91:5 92:6 93:5.
- The ids are trainee jobs, plus carrier master 17 once (i_001).
- Pattern: each `ForbidHouse` of a workplace is immediately followed by `ForbidJob` of the trainee who works there. Example from c1_01_a: `ForbidHouse 0 "farmer_tent"`, then `ForbidJob 0 58`.

**`ForbidHouse <player> "<house>"`**: 211 lines in the same 12 files, always player 0.
- House names are case-insensitive: `"STOCK_TENT"`, `"Berrycollector_house"` and `"POTTER_HOUSE"` all occur.
- Per-name counts include toolsmith_house 12, tower_house 11, weaponsmithery_bows_house 11, coatcutter_house 10 and school_house 1.

**`AllowHouse <player> "<house>"`**: 55 lines in 15 files, all multiplayer m_* scripts.
- Targets: tower_house 52, brewery_house 3.
- Examples: `m_002: AllowHouse 1 "tower_house"`, `m_018_a: AllowHouse 0 "tower_house"`.
- Inferred to bypass the normal tower unlock (bowmaker master 32).

**`Tribe <player> <TribeId>`** (56 lines in 30 files) and **`TRIBE`** (same command, upper case; 7 lines in 5 files).
- TribeId is only ever 2, 3 or 4 (examples: `c1_01_a: Tribe 1 3`, `c1_10_a: TRIBE 1 4`).
- Player 0 is never assigned a tribe, and TribeId 1 never appears. A guess is that unassigned players default to TribeId 0.

**`AddGoal 14 <player> <masterJobId>`** (`[Mission]`, "has a master of job X"): 6 lines.
- i_001 uses `AddGoal 14 0 12` (hunter master) 4 times. The briefing `c1_txt\c1_fhll\text_001003.txt` says Sven is now a master.
- i_002 uses `AddGoal 14 0 18` (miller master) and `AddGoal 14 0 19` (baker master).
- Other AddGoal types (0–22) and AddResult types are not job-related as far as the data show. AddGoal 6 is `AddGoal 6 <p> "<house>" <count>`, a building count.

### Other commands touching creatures or houses (shapes)
- `SetHouse <p> "<house>" <x> <y> [1] [1]`:
  - 2,024 lines with trailing `1`.
  - 14 lines without it (m_014_a, m_018_a: `SetHouse 0 "Baker_house" 249 226`).
  - 1 line with `1 1` (`c1_12_a: SetHouse 2 "indians_stock" 229 126 1 1`).
- `AddHouseStock <hx> <hy> "<GoodName>" <n>`: 1,554 lines in 66 files, for example `i_001: AddHouseStock 55 114 "Tools B" 10`. One misspelt `AddHousStock` (m_015).
- `AI_MainTask_CreateCreatures <p> <jobId> <x> <y> <a> <b> <c> <d>`: 216 lines in 21 files. jobId histogram: 0:3 40:44 41:39 42:33 43:10 79:9 80:17 81:8 82:9 83:14 84:11 85:6 86:10 87:3. Example: `c1_10_a: AI_MainTask_CreateCreatures 1 40 6 11 3 1 14 0`.
- Seen but not job-related: `AI_UnitLimit <p> <n>` (50 lines), `AI_SetCondition_OnNumberOfSoldiers` (5 ints), `NameTribe` / `NameChief` / `NameDescription <p> <textId>`, `SetTradeOffer` (7 ints, the first pair a house cell), `MultiplayerPopulationGoal <n>`.

---

## 6. Where display names live

**Creature names.** `data_v\gg_text\ongame_creatures_eng.sal`, with `_ger` and `_fra` variants. Each row is one NameText id:
- 0 (Not used), 1 Civilian, 2 Fruit Collector, 3 "[ Fruit Collector"
- … 16 Huntsman, 17 "[ Huntsman", 28 Woodcutter, 29 "[ Woodcutter", 30 Joiner
- … 58 Carrier, 60 Building constructor, 62 Merchant, 63 Scout, 64–66 Swordsman I–III, 67–69 Spearsman I–III, 70–72 Archer I–III
- 73 Woman, 74 Girl, 75 Boy, 76 Babygirl, 77 Babyboy
- 78–86: Butterfly, Mosquito, Rabbit, Mule, Fish, Sheep, Boar, Bear, Oxen

The `[ ` prefix marks the master form. That it is drawn as a master glyph by the font is a guess.

**House and goods names.**
- Houses: `ongame_houses_eng.sal`, 134 rows (examples: 0 Dwelling tent, 6 Woodcutter's tent, 14 Carpenter's workshop, 72 School).
- Goods: `ongame_goods_eng.sal`, 112 rows, 4 per good.

**Job-system UI strings.** Cited by row; the wording is paraphrased here.
- `ongame_misc_eng.sal`:
  - 108/109: "is a %s" / "wants to be a %s".
  - 113/114: "learns to be a %s" / "(%d%% learnt)".
  - 115–117: Diplomas list.
  - 133: Change profession.
  - 156: very experienced and can be trained.
  - 157: invented a new profession.
  - 159/160: finished school / waits in school.
  - 254/255/263: Profession, Diploma and Diplomas filter.
  - 389–392: Worker, Constructor, Trainee, Carrier.
- `ongame_misc_2_eng.sal`:
  - 1: invented a new profession (%s).
  - 2: learned a new profession (%s) in school.
  - 5: learns to be a %s (%d%% success).
- `ongame_creat_feedback_eng.sal` 47–49: learning, wanted to learn, learned a new job.

**`.sal` and `.tab` file format.** They use the same container and encryption as `.cif`: header `65,1,count,count,10,count*4`. The difference is that lines are plain NUL-terminated strings with no leading kind byte.
- The scratch `cif.py dump` cannot print them; use `cifx.py strings`.
- The repo's `parse_cif` (`src/cultures/cif.odin:35`) would reject them at line 84, which requires the first byte to be 1 or 2 and the line to be at least 2 bytes. A `.sal` reader needs a variant of that loop.
- I did not check whether `.sal` line offsets are strictly increasing (`cif.odin:73`).

**Files checked that contain no creature names:**
- `data\gui\language_eng.tab`: 161 main-menu strings.
- `data\gui\english.txt`: the source form of that table, `x "TEXT_*","…"`.

**Building help.** `data_v\fhll_data\text_200.txt` has one entry per building, keyed by the OnlineHelpJump anchor, with costs, inputs, outputs, Workers, Needs and Carriers.
- Anchors 40–43 describe constructors, merchants, scouts and carriers.
- The barracks entry lists the recruit recipes: spearsman = spear + leather armour (Clothing A); archer = bow + gambeson (Clothing B); swordsman = sword + armour. Gold promotes up to 2 levels, and a soldier can return to civilian there.

**Manual.** `D:/GOG Games/Cultures/Manual.pdf`, previously extracted to a text dump (scratch analysis, not kept); the relevant sections are §11.7, §11.10.3 and §11.11.4. Paraphrased, these sections agree with the data:
- Simple trades open to anyone: building, woodcutting, hunting, farming.
- Experience accumulates while working. At a threshold the Viking gets a permanent master certificate (shown by a hat), works more productively, and earns a bonus point for characteristic values (max 10 per characteristic).
- Switching trade before mastery loses the experience.
- The first master of a trade makes the next trades available: they become learnable by Vikings holding the prerequisite certificate, and their workplaces become buildable. A huntsman-only master can take shepherd or shoemaker, but not wooden toolmaker. This matches AllowsJobType and JobsAllowsHouse.
- School: up to 3 students at once. Any trade that already has at least one master in the tribe can be learned there, regardless of prerequisites. Students leave as masters, with no bonus point.


