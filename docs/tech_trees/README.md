# Technology trees of the four peoples

One self-contained SVG per people (light background set explicitly, no external fonts or scripts):

| File | People | TribeId in tribes.cif |
|---|---|---|
| `vikings.svg` | Vikings | 0 |
| `mayans.svg` | Mayans | 2 |
| `eskimos.svg` | Eskimos | 3 |
| `native_americans.svg` | Native Americans | 4 |

Tags: [D] read from the installed game data, [I] inferred, [U] unknown. Evidence for the data layout is in
`docs/research/survey/job-data.md` (§1 creatures, §3 tribes, §4 houses, §6 text) and the rules in `docs/JOB_SYSTEM.md`.

## What a diagram shows

- **Columns (left to right):** the Settler (civilian), then Step 1 to Step 4 = depth in the prerequisite chain, then a column
  of buildings that have no trade of their own. A band below the tree holds the military ranks.
- **Trade box:** English trade name, `Lv a/b` (JobLevel of the trainee form / master form), and inside the box the workplace
  buildings of that tribe (a trade's `Inhabitant` match in `houses.cif`). Tint = level tier (0-1, 2-3, 4-5, special).
  A pale dashed box means the tribe has no building in its list where that trade can work.
- **Blue solid edge:** prerequisite. The master certificate of the parent trade lets the settler learn the child trade
  (`AllowsJobType` of the master form, equivalently `EducatesJobType` of the trainee). The Settler's edges are the eight
  starting trades plus scout.
- **Orange dashed edge (Vikings only):** master of a trade unlocks a building (`JobsAllowsHouse`). The edge ends at the
  building's row inside the trade box that works there, or at a building in the right-hand column.
- **Purple dotted edge:** rank promotion of soldiers (`EducatesJobType` chain I to II to III).
- **Dots on buildings:** gold = in `StartHouses`; orange = unlocked by a master; grey = neither (Vikings only).

## Contents and counts

| People | Trade nodes (incl. Settler, soldiers) | Distinct buildings | Prerequisite edges | Unlock edges | Promotion edges |
|---|---|---|---|---|---|
| Vikings | 42 (1 + 32 trades + 9 ranks) | 39 (32 workplaces, 7 other) | 32 | 25 | 6 |
| Mayans | 42 | 14 (9 workplaces, 5 other) | 32 | 0 | 6 |
| Eskimos | 34 (1 + 32 trades + tribal spearman) | 6 (3 workplaces, 3 other) | 32 | 0 | 0 |
| Native Americans | 36 (1 + 32 trades + 3 tribal soldiers) | 11 (8 workplaces, 3 other) | 32 | 0 | 0 |

Workplace rows inside trade boxes repeat a building when several trades work there (Viking and Mayan archers share the
supply tent, warehouse, tower; carriers share storage and barracks), so the drawn building rows exceed the distinct count.

## Data sources

- `tribes.cif` [D]: `AllowedHouses`, `AllowedJobs` (inclusive id ranges), `StartHouses`, `JobsAllowsHouse`.
- `z_creature_descriptions.cif` [D]: trade ids, `JobLevel`, `EducatesJobType`, `AllowsJobType` (prerequisites), display-name
  row `NameText`; names from `ongame_creatures_eng.sal` (the leading "[ " master mark is dropped).
- `houses.cif` [D]: house `Inhabitant` lists (workplaces) and `NameText`; names from `ongame_houses_eng.sal`.
- Prerequisites are not in `jobdescription.cif`: that file only holds per-level tuning values (survey §2).

## Findings

- **[D] Prerequisites are not tribe-specific.** One creature table serves every people; a tribe only filters it through
  `AllowedJobs`. Every trade has exactly one prerequisite source (the Settler or one master), so each tree is a tree, not a DAG.
- **[D] Only the Vikings have house unlocks.** Tribes 2, 3 and 4 have `StartHouses` = `AllowedHouses` and no `JobsAllowsHouse`.
- **[D] Non-Viking AllowedJobs cover almost every trade, but their building lists do not.** Mayans have workplaces only for
  woodcutter, farmer, fisherman, huntsman, carrier, gold digger, goldsmith and archers; Eskimos only for huntsman, fisherman and
  carrier; Native Americans for woodcutter, fruit collector, fisherman, huntsman, carrier and archer (tribal archer 40).
  The remaining trades are drawn dashed. Whether they are learnable or usable in the original (for example through the
  school or the tribe's barracks) is [U]; the diagrams only state what the data lists.
- **[D] Viking tribal-soldier ids 40-44 are inside the Viking range `0 99` but are not drawn.** They are other peoples'
  warriors (Mayans' range 0-39 + 50-99 excludes them too); [I] the wide range is a catch-all.
- **[D] Eskimo AllowedJobs add id 43 (spearman); Native Americans add 40-42 (archer, swordsman, spearman).** These have no
  prerequisite or promotion chain. Eskimos (50-78, 90-99) and Native Americans do not allow ids 79-87, so they have no
  Viking-style archer, swordsman or spearsman ranks. Their display names reuse "Archer I", "Swordsman I", "Spearsman I".
- **[D] Swordsman and spearsman ranks have no workplace in any list.** [I] they are recruited at the barracks from goods
  (survey §6, building help); the Viking barracks employs carriers only.
- **[D] Outliers kept as they are in the data:** the Viking tower is unlocked by the bowmaker master (32), who allows no
  trade; the diagram draws that edge to the Archer III box (the tower row appears in all three archer boxes). The Viking
  warehouse is unlocked by the carrier master (17), the carrier's own trade, so no edge is drawn (orange dot only). The well
  is unlocked by the farmer master (15) and has no workers; its edge runs from Farmer to the right-hand column and passes
  behind other boxes.
- **[D] Viking tailor's workshop and merchant's house** are allowed but neither start nor unlocked, and have no inhabitant;
  they are shown grey. `HouseNeedsHouses` (home house needs dwelling tent and potter; big house needs home house and
  furniture workshop) is not drawn. [U] whether tailor and merchant houses are used.
- **[D] Mayan temple, Eskimo ice temple and Native American ancestor's temple list no `Inhabitant`**, so there is no druid
  workplace for them; they appear in the right-hand column.
- **[I] Native American woodcutter** has two house entries both named "Woodcutter's tent" (`indians_woodworker`,
  `indians_worker`); likewise two wigwams. The second entry is labelled "(second house)" by hand. Three Mayan "littleHome"
  houses and the Mayan home are all named "Dwelling".
- **[I] Trade level tiers** use the trainee form's JobLevel; the job-level column assignment (0/1, 2/3, 4/5) is as in survey §2.
- **[I] Merchant (72) and scout (73) have no master form**; they are drawn with a single level. The carrier master unlocks
  merchant; the Settler allows scout.
- **[U] Carrier/archer chip order and the Step columns** are layout only (depth in the prerequisite chain), not game data.

## Regeneration

The SVGs were produced from the game files by a scratch script (not kept in the repository); the game data is not
redistributed here, only trade and building names and their relationships.
